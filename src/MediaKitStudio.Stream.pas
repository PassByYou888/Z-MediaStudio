{ Z-MediaStudio streaming operations built on Z-MediaKit RTMP/RTSP:
    * StreamPushFile      - push MP4/MKV/FLAC file to RTMP or RTSP server
    * StreamPullToFile    - pull RTMP/RTSP stream into MP4/MKV for preview
    * TStudioStreamServer - built-in in-process RTMP or RTSP relay server }

unit MediaKitStudio.Stream;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, SyncObjs, Math,
  MediaKitStudio.Types;

type
  TStudioStreamProtocol = (sspRtmp, sspRtsp);

  TStudioStreamServer = class
  private
    FProtocol: TStudioStreamProtocol;
    FRtmp: TObject;
    FRtsp: TObject;
    FActive: Boolean;
    FPort: Integer;
    FLastLog: string;
    FLock: TCriticalSection;
    procedure HandleLog(const AText: string);
  public
    constructor Create;
    destructor Destroy; override;
    function Start(AProtocol: TStudioStreamProtocol; const AHost: string;
      APort: Integer; out AError: string): Boolean;
    procedure Stop;
    function StatsText: string;
    function TakeLog: string;
    property Active: Boolean read FActive;
    property Protocol: TStudioStreamProtocol read FProtocol;
    property Port: Integer read FPort;
  end;

function SharedStreamServer: TStudioStreamServer;
function ParseStreamProtocol(const S: string; out P: TStudioStreamProtocol): Boolean;
function StreamProtocolName(P: TStudioStreamProtocol): string;
function StreamPushFile(AProtocol: TStudioStreamProtocol; const AUrl, AInputFile: string;
  ARealtime: Boolean; ATimeoutMs: Integer; AProgress: TStudioProgressProc;
  ALog: TStudioLogProc; ACancel: PBoolean; out R: TStudioOutcome): Boolean;
function StreamPullToFile(AProtocol: TStudioStreamProtocol; const AUrl, AOutputFile: string;
  ADurationSeconds: Integer; ATimeoutMs: Integer; AProgress: TStudioProgressProc;
  ALog: TStudioLogProc; ACancel: PBoolean; out R: TStudioOutcome): Boolean;

implementation

uses
  Z.Core,
  MediaKit.Container.Types,
  MediaKit.Stream, MediaKit.Net, MediaKit.RTMP, MediaKit.RTSP;

var
  GSharedServer: TStudioStreamServer = nil;

function SharedStreamServer: TStudioStreamServer;
begin
  if GSharedServer = nil then
    GSharedServer := TStudioStreamServer.Create;
  Result := GSharedServer;
end;

type
  TPushBridge = class
  public
    Logs: TStringList;
    OnLogCB: TStudioLogProc;
    procedure HandleLog(const AText: string);
    constructor Create(AOnLog: TStudioLogProc);
    destructor Destroy; override;
  end;

  TPullBridge = class
  public
    Sink: TContainerStreamSink;
    StopFlag: PBoolean;
    MaxUs: Int64;
    Samples: Int64;
    VideoSamples: Int64;
    AudioSamples: Int64;
    OpenOk: Boolean;
    Failed: Boolean;
    Err: string;
    Info: TStreamMediaInfo;
    Logs: TStringList;
    OnLogCB: TStudioLogProc;
    OnProgress: TStudioProgressProc;
    procedure HandleLog(const AText: string);
    procedure HandleInfo(const AInfo: TStreamMediaInfo);
    procedure HandleSample(const ASample: TStreamSample);
    constructor Create(AStop: PBoolean; ADurationSeconds: Integer;
      AProgress: TStudioProgressProc; AOnLog: TStudioLogProc);
    destructor Destroy; override;
  end;

function ParseStreamProtocol(const S: string; out P: TStudioStreamProtocol): Boolean;
var
  t: string;
begin
  t := LowerCase(Trim(S));
  Result := True;
  if t = 'rtmp' then
    P := sspRtmp
  else if t = 'rtsp' then
    P := sspRtsp
  else
    Result := False;
end;

function StreamProtocolName(P: TStudioStreamProtocol): string;
begin
  if P = sspRtmp then
    Result := 'RTMP'
  else
    Result := 'RTSP';
end;

constructor TPushBridge.Create(AOnLog: TStudioLogProc);
begin
  inherited Create;
  Logs := TStringList.Create;
  OnLogCB := AOnLog;
end;

destructor TPushBridge.Destroy;
begin
  Logs.Free;
  inherited Destroy;
end;

procedure TPushBridge.HandleLog(const AText: string);
begin
  if Logs.Count < 200 then
    Logs.Add(AText)
  else
  begin
    Logs.Delete(0);
    Logs.Add(AText);
  end;
  if Assigned(OnLogCB) then
    OnLogCB(AText);
end;

constructor TPullBridge.Create(AStop: PBoolean; ADurationSeconds: Integer;
  AProgress: TStudioProgressProc; AOnLog: TStudioLogProc);
begin
  inherited Create;
  StopFlag := AStop;
  if ADurationSeconds > 0 then
    MaxUs := Int64(ADurationSeconds) * 1000000
  else
    MaxUs := 0;
  OnProgress := AProgress;
  OnLogCB := AOnLog;
  Logs := TStringList.Create;
  Samples := 0;
  VideoSamples := 0;
  AudioSamples := 0;
  OpenOk := False;
  Failed := False;
  Err := '';
  FillChar(Info, SizeOf(Info), 0);
end;

destructor TPullBridge.Destroy;
begin
  Logs.Free;
  inherited Destroy;
end;

procedure TPullBridge.HandleLog(const AText: string);
begin
  if Logs.Count < 200 then
    Logs.Add(AText)
  else
  begin
    Logs.Delete(0);
    Logs.Add(AText);
  end;
  if Assigned(OnLogCB) then
    OnLogCB(AText);
end;

procedure TPullBridge.HandleInfo(const AInfo: TStreamMediaInfo);
begin
  Info := AInfo;
  if Sink = nil then
    Exit;
  if Sink.Open(AInfo) then
    OpenOk := True
  else
  begin
    Failed := True;
    Err := '创建输出容器失败: ' + Sink.LastError;
    if StopFlag <> nil then
      StopFlag^ := True;
  end;
end;

procedure TPullBridge.HandleSample(const ASample: TStreamSample);
begin
  if Failed then
    Exit;
  if (Sink <> nil) and OpenOk then
  begin
    if not Sink.AddSample(ASample) then
    begin
      Failed := True;
      Err := '写入拉流样本失败: ' + Sink.LastError;
      if StopFlag <> nil then
        StopFlag^ := True;
      Exit;
    end;
  end;
  Inc(Samples);
  if ASample.Kind = tkVideo then
    Inc(VideoSamples)
  else
    Inc(AudioSamples);
  if Assigned(OnProgress) and ((Samples mod 20) = 1) then
    OnProgress(20 + Min(70, Integer(ASample.PTS div 1000000)),
      Format('接收流样本 %d（%.1f 秒）', [Samples, ASample.PTS / 1000000]));
  if (MaxUs > 0) and (ASample.PTS >= MaxUs) and (StopFlag <> nil) then
    StopFlag^ := True;
end;

function StreamPushFile(AProtocol: TStudioStreamProtocol; const AUrl, AInputFile: string;
  ARealtime: Boolean; ATimeoutMs: Integer; AProgress: TStudioProgressProc;
  ALog: TStudioLogProc; ACancel: PBoolean; out R: TStudioOutcome): Boolean;
var
  src: TContainerFileSource;
  err, stats, pname: string;
  bridge: TPushBridge;
  clientRtmp: TRtmpClient;
  clientRtsp: TRTSPClient;
  ok: Boolean;
  stop: Boolean;
  i: Integer;
  function Stopped: Boolean;
  begin
    Result := (Assigned(ACancel) and ACancel^) or stop;
  end;
  procedure Report(APct: Integer; const AStage: string);
  begin
    if Assigned(AProgress) then
      AProgress(APct, AStage);
  end;
begin
  Result := False;
  R.Ok := False;
  R.Summary := '推流未完成';
  R.Detail := '';
  R.OutputFile := '';
  R.OutputBytes := 0;
  pname := StreamProtocolName(AProtocol);
  if Trim(AUrl) = '' then
  begin
    R.Summary := '推流地址为空';
    Exit;
  end;
  if ATimeoutMs <= 0 then
    ATimeoutMs := 15000;
  stop := False;
  src := TContainerFileSource.Create;
  bridge := TPushBridge.Create(ALog);
  clientRtmp := nil;
  clientRtsp := nil;
  try
    Report(3, '打开待推流媒体文件…');
    if not src.Open(AInputFile, err) then
    begin
      R.Summary := '打开推流源失败: ' + err;
      Exit;
    end;
    if (not src.Info.HasVideo) and (not src.Info.HasAudio) then
    begin
      R.Summary := '推流源没有可发送的音视频轨道';
      Exit;
    end;
    Report(8, Format('连接 %s 服务器…', [pname]));
    ok := False;
    if AProtocol = sspRtmp then
    begin
      clientRtmp := TRtmpClient.Create;
      clientRtmp.OnLog := @bridge.HandleLog;
      stop := Stopped;
      ok := clientRtmp.Push(AUrl, src.Info, src, ARealtime,
        @stop, ATimeoutMs, err);
      stats := clientRtmp.Stats;
    end
    else
    begin
      clientRtsp := TRTSPClient.Create;
      clientRtsp.OnLog := @bridge.HandleLog;
      stop := Stopped;
      ok := clientRtsp.Push(AUrl, src.Info, src, ARealtime,
        @stop, ATimeoutMs, err);
      stats := clientRtsp.Stats;
    end;
    if (not ok) and (err = '') and Stopped then
      err := '已取消';
    if ok then
    begin
      R.Ok := True;
      R.Summary := Format('%s 推流完成：%s', [pname, AUrl]);
      R.Detail := Format('输入=%s；%s；realtime=%s。%s',
        [AInputFile, StreamDescribeMediaInfo(src.Info),
         BoolToStr(ARealtime, 'true', 'false'), stats]);
      if bridge.Logs.Count > 0 then
        R.Detail := R.Detail + sLineBreak + '日志: ' + bridge.Logs[bridge.Logs.Count - 1];
      Report(100, R.Summary);
      Result := True;
    end
    else
    begin
      R.Summary := Format('%s 推流失败：%s', [pname, err]);
      if bridge.Logs.Count > 0 then
      begin
        R.Detail := '';
        for i := Max(0, bridge.Logs.Count - 6) to bridge.Logs.Count - 1 do
        begin
          if R.Detail <> '' then R.Detail := R.Detail + sLineBreak;
          R.Detail := R.Detail + bridge.Logs[i];
        end;
      end
      else
        R.Detail := stats;
    end;
  except
    on E: Exception do
    begin
      R.Summary := Format('%s 推流异常：%s', [pname, E.Message]);
      R.Detail := '';
    end;
  end;
  if clientRtsp <> nil then
    clientRtsp.Free;
  if clientRtmp <> nil then
    clientRtmp.Free;
  bridge.Free;
  src.Free;
end;

function StreamPullToFile(AProtocol: TStudioStreamProtocol; const AUrl, AOutputFile: string;
  ADurationSeconds: Integer; ATimeoutMs: Integer; AProgress: TStudioProgressProc;
  ALog: TStudioLogProc; ACancel: PBoolean; out R: TStudioOutcome): Boolean;
var
  ext, err, pname, stats, fmtText: string;
  fmt: TContainerFormat;
  bridge: TPullBridge;
  clientRtmp: TRtmpClient;
  clientRtsp: TRTSPClient;
  ok, stop: Boolean;
  info: TStreamMediaInfo;
  i: Integer;
  procedure Report(APct: Integer; const AStage: string);
  begin
    if Assigned(AProgress) then
      AProgress(APct, AStage);
  end;
  function Stopped: Boolean;
  begin
    Result := Assigned(ACancel) and ACancel^;
  end;
begin
  Result := False;
  R.Ok := False;
  R.Summary := '拉流未完成';
  R.Detail := '';
  R.OutputFile := AOutputFile;
  R.OutputBytes := 0;
  pname := StreamProtocolName(AProtocol);
  if Trim(AUrl) = '' then
  begin
    R.Summary := '拉流地址为空';
    Exit;
  end;
  if Trim(AOutputFile) = '' then
  begin
    R.Summary := '拉流输出文件为空';
    Exit;
  end;
  if ADurationSeconds <= 0 then
    ADurationSeconds := 8;
  if ATimeoutMs <= 0 then
    ATimeoutMs := 5000;
  ext := LowerCase(ExtractFileExt(AOutputFile));
  if ext = '.mp4' then
  begin
    fmt := cfMP4;
    fmtText := 'MP4';
  end
  else
  begin
    fmt := cfMKV;
    fmtText := 'MKV';
  end;
  if FileExists(AOutputFile) then
  begin
    try
      DeleteFile(AOutputFile);
    except
    end;
  end;
  forceDirectories(ExtractFileDir(ExpandFileName(AOutputFile)));

  bridge := TPullBridge.Create(@stop, ADurationSeconds, AProgress, ALog);
  bridge.Sink := TContainerStreamSink.Create(fmt, AOutputFile);
  clientRtmp := nil;
  clientRtsp := nil;
  stop := False;
  Report(5, Format('连接 %s 流并协商会话…', [pname]));
  try
    ok := False;
    if AProtocol = sspRtmp then
    begin
      clientRtmp := TRtmpClient.Create;
      clientRtmp.OnLog := @bridge.HandleLog;
      clientRtmp.OnInfo := @bridge.HandleInfo;
      clientRtmp.OnSample := @bridge.HandleSample;
      ok := clientRtmp.Pull(AUrl, ATimeoutMs, @stop, info, err);
      stats := clientRtmp.Stats;
    end
    else
    begin
      clientRtsp := TRTSPClient.Create;
      clientRtsp.OnLog := @bridge.HandleLog;
      clientRtsp.OnInfo := @bridge.HandleInfo;
      clientRtsp.OnSample := @bridge.HandleSample;
      ok := clientRtsp.Pull(AUrl, ATimeoutMs, @stop, info, err);
      stats := clientRtsp.Stats;
    end;
    if bridge.Failed then
    begin
      R.Summary := Format('%s 拉流失败：%s', [pname, bridge.Err]);
      R.Detail := stats;
      Exit;
    end;
    if not bridge.OpenOk then
    begin
      if (not ok) and (err <> '') then
        R.Summary := Format('%s 拉流失败：%s', [pname, err])
      else
        R.Summary := Format('%s 拉流未收到可写入的媒体信息（超时或流未推流）', [pname]);
      if bridge.Logs.Count > 0 then
        R.Detail := bridge.Logs[bridge.Logs.Count - 1];
      Exit;
    end;
    Report(92, '写入输出容器并收尾…');
    if not bridge.Sink.Finish then
    begin
      R.Summary := Format('%s 拉流封装失败：%s', [pname, bridge.Sink.LastError]);
      R.Detail := Format('接收样本=%d（视频 %d，音频 %d）。%s',
        [bridge.Samples, bridge.VideoSamples, bridge.AudioSamples, stats]);
      if bridge.Logs.Count > 0 then
        R.Detail := R.Detail + sLineBreak + '日志: ' +
          bridge.Logs[bridge.Logs.Count - 1];
      Exit;
    end;
    if not FileExists(AOutputFile) then
    begin
      R.Summary := Format('%s 拉流结束但未生成输出文件', [pname]);
      Exit;
    end;
    R.OutputFile := AOutputFile;
    R.OutputBytes := 0;
    try
      with TFileStream.Create(AOutputFile, fmOpenRead or fmShareDenyNone) do
      begin
        R.OutputBytes := Size;
        Free;
      end;
    except
    end;
    R.Ok := True;
    R.Summary := Format('%s 拉流录制完成：%s → %s（%s，%d 样本）',
      [pname, AUrl, ExtractFileName(AOutputFile), fmtText, bridge.Samples]);
    R.Detail := Format('视频样本=%d，音频样本=%d，时长上限=%d 秒。%s',
      [bridge.VideoSamples, bridge.AudioSamples, ADurationSeconds, stats]);
    if bridge.OpenOk then
      R.Detail := R.Detail + sLineBreak + StreamDescribeMediaInfo(bridge.Info);
    Report(100, R.Summary);
    Result := True;
  except
    on E: Exception do
    begin
      R.Summary := Format('%s 拉流异常：%s', [pname, E.Message]);
      R.Detail := '';
    end;
  end;
  if clientRtsp <> nil then
    clientRtsp.Free;
  if clientRtmp <> nil then
    clientRtmp.Free;
  bridge.Sink.Free;
  bridge.Free;
end;

constructor TStudioStreamServer.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FActive := False;
  FProtocol := sspRtmp;
  FRtmp := nil;
  FRtsp := nil;
  FPort := 0;
end;

destructor TStudioStreamServer.Destroy;
begin
  Stop;
  FLock.Free;
  inherited Destroy;
end;

procedure TStudioStreamServer.HandleLog(const AText: string);
begin
  FLock.Enter;
  try
    FLastLog := AText;
  finally
    FLock.Leave;
  end;
end;

function TStudioStreamServer.Start(AProtocol: TStudioStreamProtocol;
  const AHost: string; APort: Integer; out AError: string): Boolean;
var
  rtmp: TRtmpServer;
  rtsp: TRTSPServer;
begin
  Result := False;
  AError := '';
  Stop;
  if (AHost = '') or (APort <= 0) or (APort > 65535) then
  begin
    AError := '监听地址或端口无效';
    Exit;
  end;
  FProtocol := AProtocol;
  if AProtocol = sspRtmp then
  begin
    rtmp := TRtmpServer.Create;
    rtmp.OnLog := @HandleLog;
    if not rtmp.Start(AHost, APort) then
    begin
      AError := Format('RTMP 服务器启动失败（%s:%d）', [AHost, APort]);
      rtmp.Free;
      Exit;
    end;
    FRtmp := rtmp;
    FPort := rtmp.Port;
  end
  else
  begin
    rtsp := TRTSPServer.Create;
    rtsp.OnLog := @HandleLog;
    if not rtsp.Start(AHost, APort) then
    begin
      AError := Format('RTSP 服务器启动失败（%s:%d）', [AHost, APort]);
      rtsp.Free;
      Exit;
    end;
    FRtsp := rtsp;
    FPort := rtsp.Port;
  end;
  FActive := True;
  Result := True;
end;

procedure TStudioStreamServer.Stop;
var
  rtmp: TRtmpServer;
  rtsp: TRTSPServer;
begin
  if FRtmp <> nil then
  begin
    rtmp := TRtmpServer(FRtmp);
    FRtmp := nil;
    try
      rtmp.Stop;
    except
    end;
    rtmp.Free;
  end;
  if FRtsp <> nil then
  begin
    rtsp := TRTSPServer(FRtsp);
    FRtsp := nil;
    try
      rtsp.Stop;
    except
    end;
    rtsp.Free;
  end;
  FActive := False;
  FPort := 0;
end;

function TStudioStreamServer.StatsText: string;
var
  rtmp: TRtmpServer;
  rtsp: TRTSPServer;
begin
  if not FActive then
    Exit('未启动');
  if FRtmp <> nil then
  begin
    rtmp := TRtmpServer(FRtmp);
    Result := Format('RTMP :%d 运行中 · %s', [FPort, rtmp.Stats]);
  end
  else if FRtsp <> nil then
  begin
    rtsp := TRTSPServer(FRtsp);
    Result := Format('RTSP :%d 运行中 · 发布者 %d · 播放者 %d · 收包 %d · 转发 %d',
      [FPort, rtsp.PublisherCount, rtsp.PlayerCount,
       rtsp.PublishedPackets, rtsp.ForwardedPackets]);
  end
  else
    Result := '运行中';
end;

function TStudioStreamServer.TakeLog: string;
begin
  FLock.Enter;
  try
    Result := FLastLog;
    FLastLog := '';
  finally
    FLock.Leave;
  end;
end;

finalization
  GSharedServer.Free;

end.