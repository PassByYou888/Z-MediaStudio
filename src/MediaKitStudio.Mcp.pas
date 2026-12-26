unit MediaKitStudio.Mcp;

{ Native MCP (Model Context Protocol 2025-06-18) server for Z-MediaStudio.

  Two transports share one dispatcher / tool set:
    * Streamable HTTP : POST /mcp (+ GET /health), Bearer token auth
    * stdio           : newline-delimited JSON-RPC 2.0 on stdin/stdout

  Tool calls are dispatched in-process to MediaKitStudio.Core, the same
  routines the LCL user interface calls, so the UI, CLI and MCP semantics
  can never drift apart. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, fpjson, jsonparser, fphttpserver, SyncObjs;

const
  MCP_SERVER_NAME = 'zmediastudio-mcp';
  MCP_SERVER_TITLE = 'Z-MediaStudio';
  MCP_PROTOCOL_VERSION = '2025-06-18';
  MCP_STUDIO_VERSION = '1.1.0';
  MCP_TOOL_COUNT = 7;

type
  TStudioMcpCore = class
  private
    FServerName: string;
    FVersion: string;
    FRequestCount: Int64;
    FToolCallCount: Int64;
    FToolErrorCount: Int64;
    FLog: TStringList;
    FLogLock: SyncObjs.TCriticalSection;
    FLock: SyncObjs.TCriticalSection;
    procedure AddLog(const ALine: string);
    function BuildTools: TJSONArray;
    function MakeError(AId: TJSONData; ACode: Integer; const AMessage: string): TJSONObject;
    function MakeResult(AId: TJSONData; AResultObj: TJSONObject): TJSONObject;
    function ExecTool(const AName: string; AArgs: TJSONObject; out AIsError: Boolean): TJSONObject;
    function DispatchPacket(const APkt: TJSONObject; out AIsNotification: Boolean): TJSONObject;
  public
    constructor Create(const AServerName: string = MCP_SERVER_NAME;
      const AVersion: string = MCP_STUDIO_VERSION);
    destructor Destroy; override;
    function HandleJsonText(const AReqText: string): string;
    procedure DrainLog(ALines: TStrings);
    property ServerName: string read FServerName;
    property Version: string read FVersion;
    property RequestCount: Int64 read FRequestCount;
    property ToolCallCount: Int64 read FToolCallCount;
    property ToolErrorCount: Int64 read FToolErrorCount;
  end;

  TStudioHttpServer = class(TFPHTTPServer)
  public
    procedure BindTo(const AHost: string; APort: Integer);
  end;

  TStudioMcpHttpServer = class
  private
    FCore: TStudioMcpCore;
    FServer: TStudioHttpServer;
    FBindHost: string;
    FPort: Integer;
    FToken: string;
    FPath: string;
    FStarted: Boolean;
    FLastError: string;
    FRequestCount: Int64;
    FLock: SyncObjs.TCriticalSection;
    FServeThread: TThread;
    procedure ShutdownServer;
    procedure HandleRequest(Sender: TObject; var ARequest: TFPHTTPConnectionRequest;
      var AResponse: TFPHTTPConnectionResponse);
    function GetRequestCount: Int64;
  public
    constructor Create(ACore: TStudioMcpCore; const ABindHost: string;
      APort: Integer; const AToken: string; const APath: string = '/mcp');
    destructor Destroy; override;
    function Start: Boolean;
    procedure Stop;
    function Url: string;
    function HealthUrl: string;
    property Started: Boolean read FStarted;
    property BindHost: string read FBindHost;
    property Port: Integer read FPort;
    property Token: string read FToken;
    property Path: string read FPath;
    property LastError: string read FLastError;
    property RequestCount: Int64 read GetRequestCount;
  end;

function McpServeStdio(ACore: TStudioMcpCore): Integer;

implementation

uses
  ssockets, MediaKitStudio.Core, MediaKitStudio.ConsoleIO
  {$IFDEF MSWINDOWS}, Windows{$ENDIF};

const
  TOOL_DEFS_JSON: array[0..6] of string = (
    '{"name":"mediakit_ping","title":"Z-MediaStudio 服务探活","description":"检查 Z-MediaStudio 的 MCP 服务是否在线，返回引擎、版本与可用工具数。无需参数。","inputSchema":{"type":"object","properties":{}}}',
    '{"name":"mediakit_probe","title":"媒体探测","description":"探测一个本地媒体文件：按扩展名/魔数识别格式，解析 MP4/MKV/FLAC 容器轨道（编码、分辨率、采样率、声道、样本数、时长），并返回容器描述。","inputSchema":{"type":"object","properties":{"path":{"type":"string","description":"要探测的本地文件绝对路径"}},"required":["path"]}}',
    '{"name":"mediakit_format_center","title":"格式与能力矩阵","description":"返回 Z-MediaKit FormatCenter 的格式档案与能力矩阵（扩展名、MIME、容器、编码、能力说明），可用 filter 关键字过滤。","inputSchema":{"type":"object","properties":{"filter":{"type":"string","description":"可选过滤关键字，如 mp4 / aac / opus"}}}}',
    '{"name":"mediakit_mux_raw","title":"裸流封装","description":"把裸流封装进容器：H.264/H.265 Annex-B 视频裸流 + 音频裸流（MP3/AAC ADTS/FLAC/Opus ZPK，可自动识别）→ MP4/MKV；也可只封装音频。","inputSchema":{"type":"object","properties":{"video_path":{"type":"string","description":"H.264/H.265 Annex-B 裸流路径（可空）"},"audio_path":{"type":"string","description":"音频裸流路径（可空，视频与音频至少给一项）"},"output_path":{"type":"string","description":"输出容器文件路径"},"format":{"type":"string","enum":["mp4","mkv","flac"],"description":"输出容器，默认 mp4"},"fps_num":{"type":"integer","description":"视频帧率分子，默认 30"},"fps_den":{"type":"integer","description":"视频帧率分母，默认 1"},"audio_codec":{"type":"string","enum":["auto","mp3","aac","flac","opus"],"description":"音频裸流编码，默认 auto 自动识别"}},"required":["output_path"]}}',
    '{"name":"mediakit_demux","title":"容器解封装","description":"把 MP4/MKV/FLAC 容器拆成裸流：视频轨道转为 H.264/H.265 Annex-B，音频轨道转为裸音频（AAC 自动加 ADTS 头）。","inputSchema":{"type":"object","properties":{"input_path":{"type":"string","description":"输入容器路径"},"video_output":{"type":"string","description":"视频裸流输出路径（可空）"},"audio_output":{"type":"string","description":"音频裸流输出路径（可空），至少给一项"}},"required":["input_path"]}}',
    '{"name":"mediakit_transcode_audio","title":"音频转码","description":"把音频转成 MP3/AAC/FLAC/Opus：输入支持 WAV、MP3、AAC ADTS、FLAC、Opus ZPK 以及 MP4/MKV 内的音频轨；输出容器可选 auto/mp4/mkv/flac。","inputSchema":{"type":"object","properties":{"input_path":{"type":"string"},"output_path":{"type":"string"},"codec":{"type":"string","enum":["mp3","aac","flac","opus"]},"container":{"type":"string","enum":["auto","mp4","mkv","flac"],"description":"默认 auto：FLAC→flac，Opus→mkv，其余→mp4"},"sample_rate":{"type":"integer","description":"目标采样率，0/省略=保持源采样率（Opus 固定 48000）"},"channels":{"type":"integer","description":"目标声道，0/省略=保持源（最多 2）"},"bitrate_kbps":{"type":"integer","description":"目标码率 kbps，0/省略=默认"}},"required":["input_path","output_path","codec"]}}',
    '{"name":"mediakit_generate_demo","title":"生成演示素材","description":"用内置合成器生成测试样片（彩条画面 + 440Hz 正弦音），走与生产相同的 TContainerEncoder 直编管线。","inputSchema":{"type":"object","properties":{"output_path":{"type":"string"},"format":{"type":"string","enum":["mp4","mkv","flac"],"description":"默认 mp4"},"video_codec":{"type":"string","enum":["h264","h265","none"],"description":"默认 h264"},"audio_codec":{"type":"string","enum":["mp3","aac","flac","opus","none"],"description":"默认 aac"},"width":{"type":"integer","description":"默认 160"},"height":{"type":"integer","description":"默认 120"},"frames":{"type":"integer","description":"默认 30"},"fps":{"type":"integer","description":"默认 30"},"qparam":{"type":"integer","description":"视频质量参数，默认 28"}},"required":["output_path"]}}'
  );

function ArgStr(AArgs: TJSONObject; const AName, ADef: string): string;
var
  v: TJSONData;
begin
  Result := ADef;
  if AArgs = nil then
    Exit;
  v := AArgs.Find(AName);
  if v = nil then
    Exit;
  if v.JSONType = jtNull then
    Exit;
  try
    Result := Trim(v.AsString);
  except
    Result := ADef;
  end;
end;

function ArgInt(AArgs: TJSONObject; const AName: string; ADef: Integer): Integer;
var
  v: TJSONData;
begin
  Result := ADef;
  if AArgs = nil then
    Exit;
  v := AArgs.Find(AName);
  if v = nil then
    Exit;
  if v.JSONType = jtNull then
    Exit;
  try
    Result := v.AsInteger;
  except
    Result := ADef;
  end;
end;

function OutcomeStructured(const R: TStudioOutcome): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('ok', R.Ok);
  Result.Add('summary', R.Summary);
  Result.Add('detail', R.Detail);
  Result.Add('output_file', R.OutputFile);
  Result.Add('output_bytes', R.OutputBytes);
end;

function OutcomeText(const R: TStudioOutcome): string;
begin
  if R.Detail <> '' then
    Result := R.Summary + #10 + R.Detail
  else
    Result := R.Summary;
end;

function FirstLine(const S: string): string;
var
  p: Integer;
begin
  p := Pos(#10, S);
  if p > 0 then
    Result := Copy(S, 1, p - 1)
  else
    Result := S;
  Result := Trim(StringReplace(Result, #13, '', [rfReplaceAll]));
  if Length(Result) > 120 then
    Result := Copy(Result, 1, 117) + '...';
end;

{ -------------------------------------------------------------------------- }
{ TStudioMcpCore                                                              }
{ -------------------------------------------------------------------------- }

constructor TStudioMcpCore.Create(const AServerName: string; const AVersion: string);
begin
  inherited Create;
  FServerName := AServerName;
  FVersion := AVersion;
  FRequestCount := 0;
  FToolCallCount := 0;
  FToolErrorCount := 0;
  FLog := TStringList.Create;
  FLogLock := SyncObjs.TCriticalSection.Create;
  FLock := SyncObjs.TCriticalSection.Create;
  AddLog('MCP 核心已就绪 · ' + FServerName + ' ' + FVersion);
end;

destructor TStudioMcpCore.Destroy;
begin
  FLog.Free;
  FLogLock.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TStudioMcpCore.AddLog(const ALine: string);
begin
  FLogLock.Enter;
  try
    FLog.Add(FormatDateTime('hh:nn:ss', Now) + '  ' + ALine);
    while FLog.Count > 500 do
      FLog.Delete(0);
  finally
    FLogLock.Leave;
  end;
end;

procedure TStudioMcpCore.DrainLog(ALines: TStrings);
begin
  FLogLock.Enter;
  try
    ALines.AddStrings(FLog);
    FLog.Clear;
  finally
    FLogLock.Leave;
  end;
end;

function TStudioMcpCore.BuildTools: TJSONArray;
var
  i: Integer;
  d: TJSONData;
begin
  Result := TJSONArray.Create;
  for i := Low(TOOL_DEFS_JSON) to High(TOOL_DEFS_JSON) do
  begin
    d := GetJSON(TOOL_DEFS_JSON[i]);
    Result.Add(d);
  end;
end;

function TStudioMcpCore.MakeError(AId: TJSONData; ACode: Integer;
  const AMessage: string): TJSONObject;
var
  errObj: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('jsonrpc', '2.0');
  if AId <> nil then
    Result.Add('id', AId.Clone)
  else
    Result.Add('id', TJSONNull.Create);
  errObj := TJSONObject.Create;
  errObj.Add('code', ACode);
  errObj.Add('message', AMessage);
  Result.Add('error', errObj);
end;

function TStudioMcpCore.MakeResult(AId: TJSONData; AResultObj: TJSONObject): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('jsonrpc', '2.0');
  if AId <> nil then
    Result.Add('id', AId.Clone)
  else
    Result.Add('id', TJSONNull.Create);
  if AResultObj = nil then
    AResultObj := TJSONObject.Create;
  Result.Add('result', AResultObj);
end;

function FormatCenterCount: Integer;
var
  rows: TStringList;
begin
  rows := TStringList.Create;
  try
    CollectFormatCenterRows(rows);
    Result := rows.Count;
  finally
    rows.Free;
  end;
end;


function TStudioMcpCore.ExecTool(const AName: string; AArgs: TJSONObject;
  out AIsError: Boolean): TJSONObject;
var
  text, path, vpath, apath, outpath, fmt, acodec, ccodec, container, afilter: string;
  fpsn, fpsd, rate, ch, br, w, h, frames, fps, q: Integer;
  res: TStudioOutcome;
  st: TJSONObject;
  content: TJSONArray;
  item: TJSONObject;
  summary: string;
begin
  AIsError := False;
  text := '';
  st := nil;
  summary := AName;

  if AName = 'mediakit_ping' then
  begin
    st := TJSONObject.Create;
    st.Add('ok', True);
    st.Add('service', FServerName);
    st.Add('title', MCP_SERVER_TITLE);
    st.Add('version', FVersion);
    st.Add('engine', C_STUDIO_ENGINE);
    st.Add('tools', MCP_TOOL_COUNT);
    text := StudioPingSummary + '; tools=' + IntToStr(MCP_TOOL_COUNT);
    summary := 'ping ok';
  end
  else if AName = 'mediakit_probe' then
  begin
    path := ArgStr(AArgs, 'path', '');
    if path = '' then
    begin
      AIsError := True;
      st := TJSONObject.Create;
      st.Add('ok', False);
      st.Add('error', 'missing_parameter');
      st.Add('parameter', 'path');
      text := '缺少必填参数 path';
      summary := '缺参数 path';
    end
    else
    begin
      OpProbe(path, res);
      st := OutcomeStructured(res);
      text := OutcomeText(res);
      AIsError := not res.Ok;
      summary := res.Summary;
    end;
  end
  else if AName = 'mediakit_format_center' then
  begin
    afilter := ArgStr(AArgs, 'filter', '');
    OpFormatCenter(res, afilter);
    st := OutcomeStructured(res);
    st.Add('formats', FormatCenterCount);
    text := OutcomeText(res);
    AIsError := not res.Ok;
    summary := res.Summary;
  end
  else if AName = 'mediakit_mux_raw' then
  begin
    vpath := ArgStr(AArgs, 'video_path', '');
    apath := ArgStr(AArgs, 'audio_path', '');
    outpath := ArgStr(AArgs, 'output_path', '');
    fmt := ArgStr(AArgs, 'format', 'mp4');
    fpsn := ArgInt(AArgs, 'fps_num', 30);
    fpsd := ArgInt(AArgs, 'fps_den', 1);
    acodec := ArgStr(AArgs, 'audio_codec', 'auto');
    OpMuxRaw(vpath, apath, outpath, fmt, fpsn, fpsd, acodec, res);
    st := OutcomeStructured(res);
    text := OutcomeText(res);
    AIsError := not res.Ok;
    summary := res.Summary;
  end
  else if AName = 'mediakit_demux' then
  begin
    path := ArgStr(AArgs, 'input_path', '');
    vpath := ArgStr(AArgs, 'video_output', '');
    apath := ArgStr(AArgs, 'audio_output', '');
    OpDemux(path, vpath, apath, res);
    st := OutcomeStructured(res);
    text := OutcomeText(res);
    AIsError := not res.Ok;
    summary := res.Summary;
  end
  else if AName = 'mediakit_transcode_audio' then
  begin
    path := ArgStr(AArgs, 'input_path', '');
    outpath := ArgStr(AArgs, 'output_path', '');
    ccodec := ArgStr(AArgs, 'codec', '');
    container := ArgStr(AArgs, 'container', 'auto');
    rate := ArgInt(AArgs, 'sample_rate', 0);
    ch := ArgInt(AArgs, 'channels', 0);
    br := ArgInt(AArgs, 'bitrate_kbps', 0);
    if (path = '') or (outpath = '') or (ccodec = '') then
    begin
      AIsError := True;
      st := TJSONObject.Create;
      st.Add('ok', False);
      st.Add('error', 'missing_parameter');
      st.Add('parameter', 'input_path/output_path/codec');
      text := '缺少必填参数：input_path、output_path、codec 均需提供';
      summary := '缺参数';
    end
    else
    begin
      OpTranscodeAudio(path, outpath, ccodec, container, rate, ch, br, res);
      st := OutcomeStructured(res);
      text := OutcomeText(res);
      AIsError := not res.Ok;
      summary := res.Summary;
    end;
  end
  else if AName = 'mediakit_generate_demo' then
  begin
    outpath := ArgStr(AArgs, 'output_path', '');
    fmt := ArgStr(AArgs, 'format', 'mp4');
    ccodec := ArgStr(AArgs, 'video_codec', 'h264');
    acodec := ArgStr(AArgs, 'audio_codec', 'aac');
    w := ArgInt(AArgs, 'width', 160);
    h := ArgInt(AArgs, 'height', 120);
    frames := ArgInt(AArgs, 'frames', 30);
    fps := ArgInt(AArgs, 'fps', 30);
    q := ArgInt(AArgs, 'qparam', 28);
    OpGenerateDemo(outpath, fmt, ccodec, acodec, w, h, frames, fps, q, res);
    st := OutcomeStructured(res);
    text := OutcomeText(res);
    AIsError := not res.Ok;
    summary := res.Summary;
  end
  else
  begin
    AIsError := True;
    st := TJSONObject.Create;
    st.Add('ok', False);
    st.Add('error', 'unknown_tool');
    st.Add('tool', AName);
    text := '未知工具: ' + AName;
    summary := '未知工具 ' + AName;
  end;

  Result := TJSONObject.Create;
  content := TJSONArray.Create;
  item := TJSONObject.Create;
  item.Add('type', 'text');
  item.Add('text', text);
  content.Add(item);
  Result.Add('content', content);
  Result.Add('isError', AIsError);
  if st = nil then
    st := TJSONObject.Create;
  Result.Add('structuredContent', st);

  FLock.Enter;
  try
    Inc(FToolCallCount);
    if AIsError then
      Inc(FToolErrorCount);
  finally
    FLock.Leave;
  end;
  AddLog('tools/call ' + AName + ' → ' + BoolToStr(not AIsError, 'OK', 'ERROR') +
    ' · ' + FirstLine(summary));
end;

function TStudioMcpCore.DispatchPacket(const APkt: TJSONObject;
  out AIsNotification: Boolean): TJSONObject;
var
  method, toolName: string;
  idData, paramsData: TJSONData;
  params, args, resultObj, caps, info: TJSONObject;
  tools: TJSONArray;
  isErr: Boolean;
begin
  Result := nil;
  AIsNotification := False;
  method := Trim(APkt.Get('method', ''));
  idData := APkt.Find('id');
  if idData = nil then
    AIsNotification := True;
  if method = '' then
  begin
    if AIsNotification then
      Exit;
    Result := MakeError(idData, -32600, 'Invalid Request: missing method');
    Exit;
  end;
  if Copy(method, 1, 14) = 'notifications/' then
  begin
    AIsNotification := True;
    Exit;
  end;
  if method = 'initialize' then
  begin
    resultObj := TJSONObject.Create;
    resultObj.Add('protocolVersion', MCP_PROTOCOL_VERSION);
    caps := TJSONObject.Create;
    caps.Add('tools', TJSONObject.Create);
    resultObj.Add('capabilities', caps);
    info := TJSONObject.Create;
    info.Add('name', FServerName);
    info.Add('title', MCP_SERVER_TITLE);
    info.Add('version', FVersion);
    resultObj.Add('serverInfo', info);
    resultObj.Add('instructions',
      'Z-MediaStudio：Z-MediaKit 桌面工具 + 原生 MCP API。先用 mediakit_probe 探测文件，再用 mux/demux/transcode/demo 工具处理；所有路径均为本机绝对路径。');
    AddLog('initialize → ok (protocol ' + MCP_PROTOCOL_VERSION + ')');
    Result := MakeResult(idData, resultObj);
  end
  else if method = 'ping' then
  begin
    Result := MakeResult(idData, TJSONObject.Create);
  end
  else if method = 'tools/list' then
  begin
    resultObj := TJSONObject.Create;
    tools := BuildTools;
    resultObj.Add('tools', tools);
    Result := MakeResult(idData, resultObj);
    AddLog('tools/list → ' + IntToStr(tools.Count) + ' tools');
  end
  else if method = 'tools/call' then
  begin
    toolName := '';
    args := nil;
    paramsData := APkt.Find('params');
    if paramsData is TJSONObject then
    begin
      params := TJSONObject(paramsData);
      toolName := Trim(params.Get('name', ''));
      if params.Find('arguments') is TJSONObject then
        args := TJSONObject(params.Find('arguments'));
    end;
    if toolName = '' then
    begin
      Result := MakeError(idData, -32602, 'Invalid params: tools/call requires params.name');
      Exit;
    end;
    resultObj := ExecTool(toolName, args, isErr);
    Result := MakeResult(idData, resultObj);
  end
  else if method = 'resources/list' then
  begin
    resultObj := TJSONObject.Create;
    resultObj.Add('resources', TJSONArray.Create);
    Result := MakeResult(idData, resultObj);
  end
  else if method = 'prompts/list' then
  begin
    resultObj := TJSONObject.Create;
    resultObj.Add('prompts', TJSONArray.Create);
    Result := MakeResult(idData, resultObj);
  end
  else if method = 'logging/setLevel' then
  begin
    Result := MakeResult(idData, TJSONObject.Create);
  end
  else
  begin
    if AIsNotification then
      Exit;
    Result := MakeError(idData, -32601, 'Method not found: ' + method);
  end;
end;

function TStudioMcpCore.HandleJsonText(const AReqText: string): string;
var
  data: TJSONData;
  pkt: TJSONObject;
  resp: TJSONObject;
  isNotif: Boolean;
begin
  Result := '';
  data := nil;
  try
    try
      data := GetJSON(AReqText);
    except
      on E: Exception do
      begin
        resp := MakeError(nil, -32700, 'Parse error: ' + E.Message);
        try
          Result := resp.AsJSON;
        finally
          resp.Free;
        end;
        Exit;
      end;
    end;
    if not (data is TJSONObject) then
    begin
      resp := MakeError(nil, -32600, 'Invalid Request: JSON-RPC packet must be an object');
      try
        Result := resp.AsJSON;
      finally
        resp.Free;
      end;
      Exit;
    end;
    pkt := TJSONObject(data);
    FLock.Enter;
    try
      Inc(FRequestCount);
    finally
      FLock.Leave;
    end;
    resp := DispatchPacket(pkt, isNotif);
    if (resp = nil) and isNotif then
      Exit;
    if resp <> nil then
      try
        Result := resp.AsJSON;
      finally
        resp.Free;
      end;
  finally
    data.Free;
  end;
end;

{ -------------------------------------------------------------------------- }
{ Streamable HTTP transport                                                  }
{ -------------------------------------------------------------------------- }

procedure TStudioHttpServer.BindTo(const AHost: string; APort: Integer);
begin
  Address := AHost;
  Port := Word(APort);
end;

constructor TStudioMcpHttpServer.Create(ACore: TStudioMcpCore; const ABindHost: string;
  APort: Integer; const AToken: string; const APath: string);
begin
  inherited Create;
  FCore := ACore;
  FBindHost := Trim(ABindHost);
  if FBindHost = '' then
    FBindHost := '127.0.0.1';
  FPort := APort;
  if (FPort <= 0) or (FPort > 65535) then
    FPort := 19921;
  FToken := Trim(AToken);
  FPath := Trim(APath);
  if FPath = '' then
    FPath := '/mcp';
  FStarted := False;
  FRequestCount := 0;
  FLock := SyncObjs.TCriticalSection.Create;
end;

destructor TStudioMcpHttpServer.Destroy;
begin
  Stop;
  FLock.Free;
  inherited Destroy;
end;

function TStudioMcpHttpServer.Url: string;
begin
  Result := 'http://' + FBindHost + ':' + IntToStr(FPort) + FPath;
end;

function TStudioMcpHttpServer.HealthUrl: string;
begin
  Result := 'http://' + FBindHost + ':' + IntToStr(FPort) + '/health';
end;

function TStudioMcpHttpServer.GetRequestCount: Int64;
begin
  FLock.Enter;
  try
    Result := FRequestCount;
  finally
    FLock.Leave;
  end;
end;

type
  TStudioHttpServeThread = class(TThread)
  private
    FServer: TStudioHttpServer;
    FOwner: TStudioMcpHttpServer;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TStudioMcpHttpServer; AServer: TStudioHttpServer);
  end;

constructor TStudioHttpServeThread.Create(AOwner: TStudioMcpHttpServer; AServer: TStudioHttpServer);
begin
  inherited Create(False);
  FreeOnTerminate := False;
  FOwner := AOwner;
  FServer := AServer;
end;

procedure TStudioHttpServeThread.Execute;
begin
  try
    { Active := True binds, listens and then blocks in the accept loop
      until another thread sets Active := False. }
    FServer.Active := True;
  except
    on E: Exception do
      FOwner.FLastError := E.ClassName + ': ' + E.Message;
  end;
end;

function StudioPortListening(APort: Integer): Boolean;
var
  s: ssockets.TInetSocket;
begin
  Result := False;
  try
    s := ssockets.TInetSocket.Create('127.0.0.1', Word(APort), 150);
    s.Free;
    Result := True;
  except
    Result := False;
  end;
end;

procedure TStudioMcpHttpServer.ShutdownServer;
begin
  if FServer <> nil then
  begin
    try
      FServer.Active := False;
    except
    end;
  end;
  if FServeThread <> nil then
  begin
    try
      FServeThread.WaitFor;
    except
    end;
    FServeThread.Free;
    FServeThread := nil;
  end;
  if FServer <> nil then
  begin
    try
      FServer.Free;
    except
    end;
    FServer := nil;
  end;
end;

function TStudioMcpHttpServer.Start: Boolean;
var
  i: Integer;
  ready: Boolean;
begin
  Result := False;
  FLastError := '';
  if FStarted then
  begin
    Result := True;
    Exit;
  end;
  try
    FServer := TStudioHttpServer.Create(nil);
    FServer.BindTo(FBindHost, FPort);
    FServer.Threaded := True;
    FServer.QueueSize := 32;
    FServer.AcceptIdleTimeout := 200;
    FServer.OnRequest := @HandleRequest;
    FLastError := '';
    FServeThread := TStudioHttpServeThread.Create(Self, FServer);
    ready := False;
    for i := 1 to 100 do
    begin
      if FLastError <> '' then
        Break;
      if StudioPortListening(FPort) then
      begin
        ready := True;
        Break;
      end;
      Sleep(20);
    end;
    if not ready then
    begin
      if FLastError = '' then
        FLastError := 'port ' + IntToStr(FPort) + ' is not listening after 2s';
      ShutdownServer;
      FCore.AddLog('HTTP 服务启动失败: ' + FLastError);
      Exit(False);
    end;
    FStarted := True;
    FCore.AddLog('HTTP 服务已启动: ' + Url);
    Result := True;
  except
    on E: Exception do
    begin
      FLastError := E.ClassName + ': ' + E.Message;
      FCore.AddLog('HTTP 服务启动失败: ' + FLastError);
      ShutdownServer;
      FStarted := False;
      Result := False;
    end;
  end;
end;

procedure TStudioMcpHttpServer.Stop;
begin
  if (not FStarted) and (FServer = nil) and (FServeThread = nil) then
    Exit;
  ShutdownServer;
  FStarted := False;
  FCore.AddLog('HTTP 服务已停止');
end;
procedure TStudioMcpHttpServer.HandleRequest(Sender: TObject;
  var ARequest: TFPHTTPConnectionRequest; var AResponse: TFPHTTPConnectionResponse);
var
  urlPath, method, auth, body, resp: string;
  health: TJSONObject;
  maxReqs: Int64;
begin
  method := UpperCase(Trim(ARequest.Method));
  urlPath := ARequest.URL;
  if Pos('?', urlPath) > 0 then
    urlPath := Copy(urlPath, 1, Pos('?', urlPath) - 1);
  FLock.Enter;
  try
    Inc(FRequestCount);
    maxReqs := FRequestCount;
  finally
    FLock.Leave;
  end;

  if method = 'OPTIONS' then
  begin
    AResponse.Code := 204;
    AResponse.Content := '';
    Exit;
  end;

  if (method = 'GET') and ((urlPath = '/health') or (urlPath = '/healthz')) then
  begin
    health := TJSONObject.Create;
    try
      health.Add('ok', True);
      health.Add('service', FCore.ServerName);
      health.Add('title', MCP_SERVER_TITLE);
      health.Add('version', FCore.Version);
      health.Add('transport', 'streamable-http');
      health.Add('tools', MCP_TOOL_COUNT);
      health.Add('requests', maxReqs);
      health.Add('uptime_note', 'hosted by Z-MediaStudio LCL app / CLI');
      AResponse.Code := 200;
      AResponse.ContentType := 'application/json; charset=utf-8';
      AResponse.Content := RawByteString(health.AsJSON);
    finally
      health.Free;
    end;
    Exit;
  end;

  if urlPath = '/' then
    urlPath := FPath;
  if urlPath <> FPath then
  begin
    AResponse.Code := 404;
    AResponse.ContentType := 'application/json; charset=utf-8';
    AResponse.Content := '{"ok":false,"error":"not_found","message":"Use POST ' + FPath + ' or GET /health"}';
    Exit;
  end;

  if method <> 'POST' then
  begin
    AResponse.Code := 405;
    AResponse.ContentType := 'application/json; charset=utf-8';
    AResponse.Content := '{"ok":false,"error":"method_not_allowed","message":"Use POST ' + FPath + '"}';
    Exit;
  end;

  if FToken <> '' then
  begin
    auth := Trim(ARequest.Authorization);
    if not ((auth = FToken) or SameText(auth, 'Bearer ' + FToken)) then
    begin
      AResponse.Code := 401;
      AResponse.ContentType := 'application/json; charset=utf-8';
      AResponse.Content := '{"ok":false,"error":"unauthorized","message":"Invalid or missing bearer token"}';
      FCore.AddLog('HTTP 401 unauthorized');
      Exit;
    end;
  end;

  body := ARequest.Content;
  if Trim(body) = '' then
  begin
    AResponse.Code := 400;
    AResponse.ContentType := 'application/json; charset=utf-8';
    AResponse.Content := '{"jsonrpc":"2.0","id":null,"error":{"code":-32700,"message":"空请求体"}}';
    Exit;
  end;
  resp := FCore.HandleJsonText(body);
  if Trim(resp) = '' then
  begin
    AResponse.Code := 202;
    AResponse.ContentType := 'application/json; charset=utf-8';
    AResponse.Content := '';
    Exit;
  end;
  AResponse.Code := 200;
  AResponse.ContentType := 'application/json; charset=utf-8';
  AResponse.Content := RawByteString(resp);
end;

{ -------------------------------------------------------------------------- }
{ stdio transport                                                            }
{ -------------------------------------------------------------------------- }

var
  GStdinPending: RawByteString = '';
  GStdinEof: Boolean = False;

function ReadStdinLineRaw(out ALine: RawByteString): Boolean;
{$IFDEF MSWINDOWS}
var
  h: THandle;
  buf: array[0..4095] of Byte;
  n: DWORD;
  p: Integer;
  chunk: RawByteString;
{$ENDIF}
begin
  ALine := '';
  {$IFDEF MSWINDOWS}
  if GStdinPending = '' then
    h := GetStdHandle(STD_INPUT_HANDLE);
  while True do
  begin
    p := Pos(#10, GStdinPending);
    if p > 0 then
    begin
      ALine := Copy(GStdinPending, 1, p - 1);
      Delete(GStdinPending, 1, p);
      if (Length(ALine) > 0) and (ALine[Length(ALine)] = #13) then
        SetLength(ALine, Length(ALine) - 1);
      Result := True;
      Exit;
    end;
    if GStdinEof then
      Break;
    if not ReadFile(h, buf[0], SizeOf(buf), n, nil) then
    begin
      GStdinEof := True;
      Break;
    end;
    if n = 0 then
    begin
      GStdinEof := True;
      Break;
    end;
    SetLength(chunk, n);
    Move(buf[0], chunk[1], n);
    GStdinPending := GStdinPending + chunk;
  end;
  if Length(GStdinPending) > 0 then
  begin
    ALine := GStdinPending;
    GStdinPending := '';
    Result := True;
  end
  else
    Result := False;
  {$ELSE}
  if not EOF(Input) then
  begin
    ReadLn(Input, ALine);
    Result := True;
  end
  else
    Result := False;
  {$ENDIF}
end;

function StripUtf8Bom(const S: string): string;
begin
  if (Length(S) >= 3) and (S[1] = #$EF) and (S[2] = #$BB) and (S[3] = #$BF) then
    Result := Copy(S, 4, MaxInt)
  else
    Result := S;
end;

function McpServeStdio(ACore: TStudioMcpCore): Integer;
var
  line, resp: RawByteString;
begin
  Result := 0;
  while ReadStdinLineRaw(line) do
  begin
    if Trim(string(line)) = '' then
      Continue;
    resp := RawByteString(ACore.HandleJsonText(StripUtf8Bom(string(line))));
    if resp <> '' then
      ConOut(string(resp) + #10);
  end;
end;

end.