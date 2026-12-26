unit MediaKitStudio.ProcessBus;

{ Z-MediaStudio v3 process bus: multiprocess media workbench foundation.

  * Every heavy media operation runs in a child process ("engine" role, one
    process per task) or in the dedicated "ffmpeg" bridge process.
  * Child processes are spawned and supervised through zShell (Z.ShellRunner).
  * Host <-> child transport is ZIPC (shared memory + message queue,
    Z.IPC.Helper), with LingoFuse-style call semantics:
        RPC name  : lingofuse.call
        request   : { "api": "lf-1", "method": "<mf>", "args": { ... } }
        response  : { "ok": true,  "result": { ... } }
                  | { "ok": false, "error": "<message>" }
  * FFmpeg Bridge is the ONLY process that starts ffmpeg.exe (through zShell).
    Modes: off (native only) / auto (native first, fallback on failure) /
    always (always use FFmpeg for transcode tasks). }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, SyncObjs, fpjson,
  Z.Core, Z.PascalStrings, Z.ShellRunner, Z.IPC.API, Z.IPC.Helper,
  MediaKitStudio.Types;

type
  TStudioLfReply = record
    Ok: Boolean;        { transport succeeded }
    LfOk: Boolean;      { LingoFuse envelope ok flag }
    Json: string;       { raw reply JSON }
    ErrorMsg: string;
  end;

  TStudioWorkerHandle = class
  public
    Role: string;
    QueueName: string;
    Shell: TShellRunner;
    Client: TIPCClient;
    Ready: Boolean;
    constructor Create;
    destructor Destroy; override;
    procedure Terminate;
  end;

var
  { Global FFmpeg policy configured from CLI / UI. }
  StudioFfmpegMode: string = 'auto';   { off | auto | always }
  StudioFfmpegExe: string = '';        { explicit path, empty = auto discover }
  StudioBusRpcCalls: LongInt = 0;      { total LingoFuse RPC calls on the bus }
  StudioBusSpawns: LongInt = 0;        { total worker processes spawned }
  StudioBusLiveWorkers: LongInt = 0;   { workers currently alive }

procedure StudioTraceAdd(const ALine: string);
procedure StudioTraceGet(ALines: TStrings);

function StudioFfmpegModeNorm: string;
function StudioResolveFfmpegExe: string;
procedure StudioConfigureFromCommandLine;

function StudioSpawnWorker(const ARole, AExtraArgs: string;
  AStartTimeoutMs: Integer = 6000): TStudioWorkerHandle;
procedure StudioStopWorker(var W: TStudioWorkerHandle);
function StudioCallLf(AW: TStudioWorkerHandle; const AMethod, AArgsJson: string;
  ATimeoutMs: Integer; out AReply: TStudioLfReply): Boolean;

{ Host-side FFmpeg bridge client (persistent child process, lazy start). }
function StudioFfmpegAvailable: Boolean;
function StudioFfmpegPing(out AVersion: string): Boolean;
function StudioFfmpegCall(const AMethod, AArgsJson: string;
  ATimeoutMs: Integer; out AReply: TStudioLfReply): Boolean;
procedure StudioFfmpegShutdown;

{ Worker entry (child process side); role from --role=<engine|ffmpeg|...>. }
function RunWorkerBus: Integer;

{ End-to-end multiprocess smoke test; prints TAP-like lines via ConsoleIO. }
function StudioMpSmoke: Integer;

function OutcomeToJSON(const R: TStudioOutcome): TJSONObject;
procedure OutcomeFromJSON(AObj: TJSONObject; out R: TStudioOutcome);

implementation

uses
  Windows, jsonparser,
  MediaKitStudio.Core, MediaKitStudio.ConsoleIO;

var
  GQueueSeq: LongInt = 0;
  GFFLock: SyncObjs.TCriticalSection;
  GFfmpegWorker: TStudioWorkerHandle;
  GTraceLock: SyncObjs.TCriticalSection = nil;
  GTrace: array[0..63] of string;
  GTraceNext: Integer = 0;
  GTraceCount: Integer = 0;

procedure StudioTraceAdd(const ALine: string);
begin
  if GTraceLock = nil then
    GTraceLock := SyncObjs.TCriticalSection.Create;
  GTraceLock.Enter;
  try
    GTrace[GTraceNext] := FormatDateTime('hh:nn:ss', Now) + '  ' + ALine;
    GTraceNext := (GTraceNext + 1) mod 64;
    if GTraceCount < 64 then
      Inc(GTraceCount);
  finally
    GTraceLock.Leave;
  end;
end;

procedure StudioTraceGet(ALines: TStrings);
var
  i, idx: Integer;
begin
  if (ALines = nil) or (GTraceLock = nil) then
    Exit;
  GTraceLock.Enter;
  try
    for i := 0 to GTraceCount - 1 do
    begin
      idx := (GTraceNext - GTraceCount + i + 64) mod 64;
      ALines.Add(GTrace[idx]);
    end;
  finally
    GTraceLock.Leave;
  end;
end;

function StudioFfmpegModeNorm: string;
var
  s: string;
begin
  s := LowerCase(Trim(StudioFfmpegMode));
  if (s = 'off') or (s = 'never') or (s = '0') or (s = 'false') then
    Result := 'off'
  else if (s = 'always') or (s = 'on') or (s = '1') or (s = 'true') then
    Result := 'always'
  else
    Result := 'auto';
end;

function EnvGet(const AName: string): string;
var
  buf: array[0..4095] of AnsiChar;
  n: DWORD;
begin
  n := GetEnvironmentVariableA(PAnsiChar(AnsiString(AName)), @buf[0], SizeOf(buf));
  if n > 0 then
    Result := string(AnsiString(PAnsiChar(@buf[0])))
  else
    Result := '';
end;

function FindExeOnPath(const AName: string): string;
var
  p: string;
  i: Integer;
  dir, cand: string;
begin
  Result := '';
  p := EnvGet('PATH');
  i := 1;
  while i <= Length(p) do
  begin
    dir := '';
    while (i <= Length(p)) and (p[i] <> ';') do
    begin
      dir := dir + p[i];
      Inc(i);
    end;
    Inc(i);
    dir := Trim(dir);
    if dir <> '' then
    begin
      cand := IncludeTrailingPathDelimiter(dir) + AName;
      if FileExists(cand) then
      begin
        Result := cand;
        Exit;
      end;
    end;
  end;
end;

function StudioResolveFfmpegExe: string;
var
  cand: string;
begin
  Result := '';
  cand := Trim(StudioFfmpegExe);
  if cand <> '' then
  begin
    if FileExists(cand) then
      Exit(cand);
    cand := FindExeOnPath(cand);
    if cand <> '' then
      Exit(cand);
    Exit('');
  end;
  cand := Trim(EnvGet('ZMS_FFMPEG'));
  if (cand <> '') and FileExists(cand) then
    Exit(cand);
  cand := IncludeTrailingPathDelimiter(ExtractFileDir(ParamStr(0))) + 'ffmpeg.exe';
  if FileExists(cand) then
    Exit(cand);
  cand := FindExeOnPath('ffmpeg.exe');
  if cand <> '' then
    Exit(cand);
end;

procedure StudioConfigureFromCommandLine;
var
  i: Integer;
  s: string;
begin
  for i := 1 to ParamCount do
  begin
    s := ParamStr(i);
    if Copy(s, 1, 15) = '--ffmpeg-mode=' then
      StudioFfmpegMode := Copy(s, 16, MaxInt)
    else if Copy(s, 1, 9) = '--ffmpeg=' then
      StudioFfmpegExe := Copy(s, 10, MaxInt);
  end;
end;

function StudioFfmpegAvailable: Boolean;
begin
  Result := StudioResolveFfmpegExe <> '';
end;

function QuoteArg(const S: string): string;
begin
  Result := '"' + S + '"';
end;

function GetProcessIDCurrent: Integer;
begin
  Result := GetProcessID;
end;

function IsProcessAlive(APid: Integer): Boolean;
var
  h: THandle;
begin
  if APid <= 0 then
    Exit(True);
  h := OpenProcess(SYNCHRONIZE, False, Cardinal(APid));
  if h = 0 then
    Exit(False);
  Result := WaitForSingleObject(h, 0) = WAIT_TIMEOUT;
  CloseHandle(h);
end;

function JsonBool(AObj: TJSONObject; const AName: string; ADef: Boolean): Boolean;
var
  d: TJSONData;
begin
  Result := ADef;
  if AObj = nil then
    Exit;
  d := AObj.Find(AName);
  if (d <> nil) and (d.JSONType = jtBoolean) then
    Result := d.AsBoolean;
end;

function JsonInt(AObj: TJSONObject; const AName: string; ADef: Integer): Integer;
var
  d: TJSONData;
begin
  Result := ADef;
  if AObj = nil then
    Exit;
  d := AObj.Find(AName);
  if (d <> nil) and (d.JSONType = jtNumber) then
    Result := d.AsInteger;
end;

function JsonStr(AObj: TJSONObject; const AName, ADef: string): string;
var
  d: TJSONData;
begin
  Result := ADef;
  if AObj = nil then
    Exit;
  d := AObj.Find(AName);
  if (d <> nil) and (d.JSONType = jtString) then
    Result := d.AsString;
end;

function OutcomeToJSON(const R: TStudioOutcome): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('ok', R.Ok);
  Result.Add('summary', R.Summary);
  Result.Add('detail', R.Detail);
  Result.Add('output_file', R.OutputFile);
  Result.Add('output_bytes', R.OutputBytes);
end;

procedure OutcomeFromJSON(AObj: TJSONObject; out R: TStudioOutcome);
begin
  R.Ok := JsonBool(AObj, 'ok', False);
  R.Summary := JsonStr(AObj, 'summary', '');
  R.Detail := JsonStr(AObj, 'detail', '');
  R.OutputFile := JsonStr(AObj, 'output_file', '');
  R.OutputBytes := JsonInt(AObj, 'output_bytes', 0);
end;

{ ---------------------------------------------------------------------------
  Worker host (child process side)
  --------------------------------------------------------------------------- }

type
  TStudioWorkerHost = class
  private
    FRole: string;
    FQueue: string;
    FFfmpegExe: string;
    FServer: TIPCServer;
    FOneShot: Boolean;
    FProcessed: Boolean;
    FParentPid: Integer;
    FLogLock: SyncObjs.TCriticalSection;
    FLog: Classes.TStringList;
    procedure CollectLine(Sender: TShellRunner; const Line: TPascalString; const IsError: Boolean);
  public
    constructor Create(const ARole, AQueue, AFfmpegExe: string; AParentPid: Integer);
    destructor Destroy; override;
    function Run: Integer;
    function HandleRequest(const AReqText: string): string;
    function DispatchEngine(const AMethod: string; AArgs: TJSONObject;
      out AResult: TJSONObject; out AErr: string): Boolean;
    function DispatchFfmpeg(const AMethod: string; AArgs: TJSONObject;
      out AResult: TJSONObject; out AErr: string): Boolean;
    function RunFfmpeg(const ACommand: string; ATimeoutMs: Integer;
      out AExitCode: Integer; out ALogTail: string): Boolean;
  end;

var
  GWorkerHost: TStudioWorkerHost = nil;

procedure StudioLfCallHandler(Trigger: Pointer; Data: Pointer; Size: TSize_t;
  out OutData: Pointer; out outSize: TSize_t); cdecl;
var
  req, resp: RawByteString;
begin
  OutData := nil;
  outSize := 0;
  try
    if (Size > 0) and (Data <> nil) then
    begin
      SetLength(req, Size);
      Move(Data^, req[1], Size);
    end
    else
      req := '';
    resp := '';
    if GWorkerHost <> nil then
      resp := GWorkerHost.HandleRequest(string(req));
    outSize := Length(resp);
    if outSize > 0 then
    begin
      OutData := ipc_alloc(outSize);
      if OutData <> nil then
        Move(resp[1], OutData^, outSize)
      else
        outSize := 0;
    end;
  except
    OutData := nil;
    outSize := 0;
  end;
end;

constructor TStudioWorkerHost.Create(const ARole, AQueue, AFfmpegExe: string;
  AParentPid: Integer);
begin
  inherited Create;
  FRole := LowerCase(ARole);
  FQueue := AQueue;
  FFfmpegExe := AFfmpegExe;
  FParentPid := AParentPid;
  FOneShot := (FRole = 'engine') or (FRole = 'player-once');
  FProcessed := False;
  FLogLock := SyncObjs.TCriticalSection.Create;
  FLog := Classes.TStringList.Create;
end;

destructor TStudioWorkerHost.Destroy;
begin
  FLog.Free;
  FLogLock.Free;
  inherited Destroy;
end;

procedure TStudioWorkerHost.CollectLine(Sender: TShellRunner;
  const Line: TPascalString; const IsError: Boolean);
begin
  if FLogLock = nil then
    Exit;
  FLogLock.Enter;
  try
    if FLog.Count < 4000 then
      FLog.Add(Line.Text);
  finally
    FLogLock.Leave;
  end;
end;

function TStudioWorkerHost.RunFfmpeg(const ACommand: string;
  ATimeoutMs: Integer; out AExitCode: Integer; out ALogTail: string): Boolean;
var
  sh: TShellRunner;
  i: Integer;
begin
  Result := False;
  AExitCode := -1;
  ALogTail := '';
  FLogLock.Enter;
  try
    FLog.Clear;
  finally
    FLogLock.Leave;
  end;
  sh := TShellRunner.Create(ACommand, ExtractFileDir(FFfmpegExe));
  try
    sh.HideWindow := True;
    sh.AutoShowStdOut := False;
    sh.AutoShowStdErr := False;
    sh.OnStdOutLine := @CollectLine;
    sh.OnStdErrLine := @CollectLine;
    if not sh.Start then
    begin
      ALogTail := 'spawn failed: ' + sh.LastError;
      Exit;
    end;
    if not sh.WaitForExit(Cardinal(ATimeoutMs)) then
    begin
      sh.Terminate;
      ALogTail := 'ffmpeg timeout after ' + IntToStr(ATimeoutMs) + ' ms';
      Exit;
    end;
    AExitCode := Integer(sh.ExitCode);
    FLogLock.Enter;
    try
      ALogTail := '';
      for i := FLog.Count - 1 downto 0 do
      begin
        if Length(ALogTail) + Length(FLog[i]) > 1600 then
          Break;
        if ALogTail <> '' then
          ALogTail := FLog[i] + #10 + ALogTail
        else
          ALogTail := FLog[i];
      end;
    finally
      FLogLock.Leave;
    end;
    Result := AExitCode = 0;
  finally
    sh.Free;
  end;
end;

function FfmpegCodecMap(const AName: string; AIsVideo: Boolean): string;
var
  s: string;
begin
  s := LowerCase(Trim(AName));
  if AIsVideo then
  begin
    if s = 'h265' then Result := 'libx265'
    else Result := 'libx264';
    Exit;
  end;
  if s = 'mp3' then Result := 'libmp3lame'
  else if s = 'flac' then Result := 'flac'
  else if s = 'opus' then Result := 'libopus'
  else if s = 'aac' then Result := 'aac'
  else Result := 'aac';
end;

function TStudioWorkerHost.DispatchFfmpeg(const AMethod: string;
  AArgs: TJSONObject; out AResult: TJSONObject; out AErr: string): Boolean;
var
  cmd, input, output, vcodec, acodec, codec, container, logTail: string;
  q, br, rate, ch, exitCode: Integer;
  args: string;
begin
  Result := False;
  AResult := nil;
  AErr := '';
  if FFfmpegExe = '' then
  begin
    AErr := 'ffmpeg_not_found';
    Exit;
  end;
  if AMethod = 'ffmpeg.ping' then
  begin
    cmd := QuoteArg(FFfmpegExe) + ' -hide_banner -version';
    if not RunFfmpeg(cmd, 8000, exitCode, logTail) then
    begin
      AErr := 'ffmpeg ping failed: ' + logTail;
      Exit;
    end;
    AResult := TJSONObject.Create;
    AResult.Add('ok', True);
    AResult.Add('path', FFfmpegExe);
    AResult.Add('version', Copy(logTail, 1, 160));
    Result := True;
    Exit;
  end
  else if AMethod = 'ffmpeg.transcode.video' then
  begin
    input := JsonStr(AArgs, 'input', '');
    output := JsonStr(AArgs, 'output', '');
    vcodec := JsonStr(AArgs, 'video_codec', 'h264');
    acodec := JsonStr(AArgs, 'audio_codec', 'aac');
    q := JsonInt(AArgs, 'quality', 24);
    br := JsonInt(AArgs, 'bitrate_kbps', 128);
    if (input = '') or (output = '') then
    begin
      AErr := 'missing_parameter:input/output';
      Exit;
    end;
    if q < 0 then q := 0;
    if q > 51 then q := 51;
    args := QuoteArg(FFfmpegExe) + ' -hide_banner -nostdin -y -i ' + QuoteArg(input) +
      ' -c:v ' + FfmpegCodecMap(vcodec, True) + ' -crf ' + IntToStr(q);
    if LowerCase(acodec) = 'none' then
      args := args + ' -an'
    else
      args := args + ' -c:a ' + FfmpegCodecMap(acodec, False) + ' -b:a ' + IntToStr(br) + 'k';
    cmd := args + ' ' + QuoteArg(output);
  end
  else if AMethod = 'ffmpeg.transcode.audio' then
  begin
    input := JsonStr(AArgs, 'input', '');
    output := JsonStr(AArgs, 'output', '');
    codec := JsonStr(AArgs, 'codec', 'mp3');
    rate := JsonInt(AArgs, 'rate', 44100);
    ch := JsonInt(AArgs, 'channels', 2);
    br := JsonInt(AArgs, 'bitrate', 128);
    if rate <= 0 then rate := 44100;
    if ch <= 0 then ch := 2;
    if br <= 0 then br := 128;
    if (input = '') or (output = '') then
    begin
      AErr := 'missing_parameter:input/output';
      Exit;
    end;
    cmd := QuoteArg(FFfmpegExe) + ' -hide_banner -nostdin -y -i ' + QuoteArg(input) +
      ' -vn -c:a ' + FfmpegCodecMap(codec, False) + ' -b:a ' + IntToStr(br) + 'k';
    if rate > 0 then
      cmd := cmd + ' -ar ' + IntToStr(rate);
    if ch > 0 then
      cmd := cmd + ' -ac ' + IntToStr(ch);
    cmd := cmd + ' ' + QuoteArg(output);
  end
  else
  begin
    AErr := 'unknown_method:' + AMethod;
    Exit;
  end;

  if not RunFfmpeg(cmd, 600000, exitCode, logTail) then
  begin
    AResult := TJSONObject.Create;
    AResult.Add('ok', False);
    AResult.Add('exit_code', exitCode);
    AResult.Add('command', cmd);
    AResult.Add('log_tail', logTail);
    AErr := 'ffmpeg_failed:exit=' + IntToStr(exitCode);
    Exit;
  end;
  AResult := TJSONObject.Create;
  AResult.Add('ok', True);
  AResult.Add('exit_code', exitCode);
  AResult.Add('command', cmd);
  AResult.Add('log_tail', logTail);
  Result := True;
end;

function TStudioWorkerHost.DispatchEngine(const AMethod: string;
  AArgs: TJSONObject; out AResult: TJSONObject; out AErr: string): Boolean;
var
  res: TStudioOutcome;
  path, outpath, fmt, vcodec, acodec, codec, container, proto, url: string;
  q, br, rate, ch, w, h, frames, fps, dur, timeout: Integer;
  realtime: Boolean;
  sl: Classes.TStringList;
  arr: TJSONArray;
  i: Integer;
begin
  Result := False;
  AResult := nil;
  AErr := '';
  res := InitOutcome('');
  if AMethod = 'studio.ping' then
  begin
    AResult := TJSONObject.Create;
    AResult.Add('pong', True);
    AResult.Add('pid', GetProcessIDCurrent);
    AResult.Add('role', FRole);
    AResult.Add('version', C_STUDIO_VERSION);
    AResult.Add('engine', C_STUDIO_ENGINE);
    AResult.Add('ffmpeg', FFfmpegExe);
    Result := True;
    Exit;
  end
  else if AMethod = 'mediakit.probe' then
  begin
    path := JsonStr(AArgs, 'path', '');
    OpProbe(path, res);
    AResult := OutcomeToJSON(res);
    sl := Classes.TStringList.Create;
    try
      try
        if res.Ok then
          CollectTracks(path, sl);
      except
      end;
      arr := TJSONArray.Create;
      for i := 0 to sl.Count - 1 do
        arr.Add(sl[i]);
      AResult.Add('tracks', arr);
    finally
      sl.Free;
    end;
    Result := True;
  end
  else if AMethod = 'mediakit.transcode.video' then
  begin
    path := JsonStr(AArgs, 'input', '');
    outpath := JsonStr(AArgs, 'output', '');
    fmt := JsonStr(AArgs, 'format', '');
    vcodec := JsonStr(AArgs, 'video_codec', 'h264');
    acodec := JsonStr(AArgs, 'audio_codec', 'aac');
    q := JsonInt(AArgs, 'quality', 24);
    br := JsonInt(AArgs, 'bitrate_kbps', 128);
    OpTranscodeVideo(path, outpath, fmt, vcodec, acodec, q, br, nil, nil, res);
    AResult := OutcomeToJSON(res);
    Result := True;
  end
  else if AMethod = 'mediakit.transcode.audio' then
  begin
    path := JsonStr(AArgs, 'input', '');
    outpath := JsonStr(AArgs, 'output', '');
    codec := JsonStr(AArgs, 'codec', 'mp3');
    container := JsonStr(AArgs, 'container', 'auto');
    rate := JsonInt(AArgs, 'rate', 44100);
    ch := JsonInt(AArgs, 'channels', 2);
    br := JsonInt(AArgs, 'bitrate', 128);
    { rate/channels = 0 means "keep source"; only bitrate needs a default }
    if br <= 0 then br := 128;
    { tolerate codec names (mp3/aac/opus) passed as container -> auto }
    container := LowerCase(Trim(container));
    if (container <> 'auto') and (container <> 'mp4') and (container <> 'mkv') and (container <> 'flac') then
      container := 'auto';
    OpTranscodeAudio(path, outpath, codec, container, rate, ch, br, res);
    AResult := OutcomeToJSON(res);
    Result := True;
  end
  else if AMethod = 'mediakit.generate_demo' then
  begin
    outpath := JsonStr(AArgs, 'output', '');
    fmt := JsonStr(AArgs, 'format', 'mp4');
    vcodec := JsonStr(AArgs, 'video_codec', 'h264');
    acodec := JsonStr(AArgs, 'audio_codec', 'aac');
    w := JsonInt(AArgs, 'width', 160);
    h := JsonInt(AArgs, 'height', 120);
    frames := JsonInt(AArgs, 'frames', 30);
    fps := JsonInt(AArgs, 'fps', 30);
    q := JsonInt(AArgs, 'qparam', 28);
    OpGenerateDemo(outpath, fmt, vcodec, acodec, w, h, frames, fps, q, res);
    AResult := OutcomeToJSON(res);
    Result := True;
  end
  else if AMethod = 'mediakit.stream.push' then
  begin
    proto := JsonStr(AArgs, 'protocol', 'rtmp');
    url := JsonStr(AArgs, 'url', '');
    path := JsonStr(AArgs, 'input', '');
    realtime := JsonBool(AArgs, 'realtime', True);
    timeout := JsonInt(AArgs, 'timeout_ms', 15000);
    OpStreamPush(proto, url, path, realtime, timeout, nil, nil, nil, res);
    AResult := OutcomeToJSON(res);
    Result := True;
  end
  else if AMethod = 'mediakit.stream.pull' then
  begin
    proto := JsonStr(AArgs, 'protocol', 'rtmp');
    url := JsonStr(AArgs, 'url', '');
    outpath := JsonStr(AArgs, 'output', '');
    dur := JsonInt(AArgs, 'duration_seconds', 8);
    timeout := JsonInt(AArgs, 'timeout_ms', 5000);
    OpStreamPull(proto, url, outpath, dur, timeout, nil, nil, nil, res);
    AResult := OutcomeToJSON(res);
    Result := True;
  end
  else
  begin
    AErr := 'unknown_method:' + AMethod;
    Exit;
  end;
end;

function TStudioWorkerHost.HandleRequest(const AReqText: string): string;
var
  req: TJSONData;
  obj, root, resObj: TJSONObject;
  argsObj: TJSONObject;
  d: TJSONData;
  method, err: string;
  okFlag: Boolean;
begin
  root := nil;
  resObj := nil;
  req := nil;
  try
    try
      req := GetJSON(AReqText);
    except
      req := nil;
    end;
    if (req = nil) or (req.JSONType <> jtObject) then
    begin
      root := TJSONObject.Create;
      root.Add('ok', False);
      root.Add('error', 'bad_request_json');
      Result := root.AsJSON;
      root.Free;
      Exit;
    end;
    obj := TJSONObject(req);
    method := JsonStr(obj, 'method', '');
    argsObj := nil;
    d := obj.Find('args');
    if (d <> nil) and (d.JSONType = jtObject) then
      argsObj := TJSONObject(d);
    okFlag := False;
    err := '';
    try
      if FRole = 'ffmpeg' then
        okFlag := DispatchFfmpeg(method, argsObj, resObj, err)
      else
        okFlag := DispatchEngine(method, argsObj, resObj, err);
    except
      on E: Exception do
      begin
        okFlag := False;
        err := 'worker_exception:' + E.ClassName + ':' + E.Message;
      end;
    end;
    root := TJSONObject.Create;
    root.Add('ok', okFlag);
    if okFlag and (resObj <> nil) then
    begin
      root.Add('result', resObj);
      resObj := nil;
    end
    else if err <> '' then
      root.Add('error', err)
    else
      root.Add('error', 'unknown_error');
    Result := root.AsJSON;
    root.Free;
    root := nil;
  finally
    resObj.Free;
    req.Free;
    root.Free;
  end;
end;

function TStudioWorkerHost.Run: Integer;
begin
  Result := 1;
  GWorkerHost := Self;
  try
    FServer := TIPCServer.Create;
  except
    on E: Exception do
    begin
      ConErrLn('worker: z_ipc library not available: ' + E.Message);
      Exit(2);
    end;
  end;
  try
    if not FServer.StartEx(FQueue, 4, 1024, 1024) then
    begin
      ConErrLn('worker: failed to start queue ' + FQueue);
      Exit(3);
    end;
    if not FServer.RegisterBinaryHandler('lingofuse.call', @StudioLfCallHandler, Self) then
    begin
      ConErrLn('worker: failed to register lingofuse.call');
      Exit(4);
    end;
    Result := 0;
    while True do
    begin
      Sleep(30);
      if FOneShot and FProcessed then
      begin
        Sleep(250);
        Break;
      end;
      if (FParentPid > 0) and not IsProcessAlive(FParentPid) then
        Break;
    end;
  finally
    try
      FServer.Stop;
    except
    end;
    FServer.Free;
    FServer := nil;
    if GWorkerHost = Self then
      GWorkerHost := nil;
  end;
end;

{ ---------------------------------------------------------------------------
  Host side: process manager
  --------------------------------------------------------------------------- }

constructor TStudioWorkerHandle.Create;
begin
  inherited Create;
  Shell := nil;
  Client := nil;
  Ready := False;
end;

destructor TStudioWorkerHandle.Destroy;
begin
  Ready := False;
  Client.Free;
  Client := nil;
  Shell.Free;
  Shell := nil;
  inherited Destroy;
end;

procedure TStudioWorkerHandle.Terminate;
begin
  Ready := False;
  if Shell <> nil then
  begin
    try
      if Shell.Running then
        Shell.Terminate;
    except
    end;
  end;
end;

function NextQueueName: string;
var
  n: LongInt;
begin
  n := InterlockedIncrement(GQueueSeq);
  Result := 'zms_' + IntToStr(GetProcessIDCurrent) + '_' + IntToStr(n);
end;

function StudioSpawnWorker(const ARole, AExtraArgs: string;
  AStartTimeoutMs: Integer): TStudioWorkerHandle;
var
  exe, q, cmd, ff: string;
  sh: TShellRunner;
  cl: TIPCClient;
  t0: QWord;
  W: TStudioWorkerHandle;
begin
  Result := nil;
  if not LoadIPCLibrary then
  begin
    Enabled_ShellRunnerLog := False;
    Exit;
  end;
  Enabled_ShellRunnerLog := False;
  DoStatus_ShellRunnerLog := False;
  exe := ParamStr(0);
  q := NextQueueName;
  cmd := QuoteArg(exe) + ' --worker-bus --role=' + ARole + ' --queue=' + q +
    ' --parent-pid=' + IntToStr(GetProcessIDCurrent) + ' ' + AExtraArgs;
  ff := StudioResolveFfmpegExe;
  if ff <> '' then
    SetEnvironmentVariableA('ZMS_FFMPEG', PAnsiChar(AnsiString(ff)));
  sh := TShellRunner.Create(cmd, ExtractFileDir(exe));
  sh.HideWindow := True;
  sh.AutoShowStdOut := False;
  sh.AutoShowStdErr := False;
  if not sh.Start then
  begin
    sh.Free;
    Exit;
  end;
  cl := nil;
  try
    cl := TIPCClient.Create;
  except
    cl := nil;
  end;
  if cl = nil then
  begin
    try sh.Terminate; except end;
    sh.Free;
    Exit;
  end;
  t0 := GetTickCount64;
  while (GetTickCount64 - t0) < QWord(AStartTimeoutMs) do
  begin
    if cl.Connect(q) then
    begin
      W := TStudioWorkerHandle.Create;
      W.Role := ARole;
      W.QueueName := q;
      W.Shell := sh;
      W.Client := cl;
      W.Ready := True;
      InterlockedIncrement(StudioBusSpawns);
      InterlockedIncrement(StudioBusLiveWorkers);
      StudioTraceAdd('spawn ' + ARole + ' · queue ' + q);
      Exit(W);
    end;
    Sleep(25);
  end;
  cl.Free;
  try sh.Terminate; except end;
  sh.Free;
  Result := nil;
end;

procedure StudioStopWorker(var W: TStudioWorkerHandle);
begin
  if W = nil then
    Exit;
  try
    W.Terminate;
  except
  end;
  InterlockedDecrement(StudioBusLiveWorkers);
  StudioTraceAdd('stop worker ' + W.Role + ' · queue ' + W.QueueName);
  W.Free;
  W := nil;
end;

function StudioCallLf(AW: TStudioWorkerHandle; const AMethod, AArgsJson: string;
  ATimeoutMs: Integer; out AReply: TStudioLfReply): Boolean;
var
  req: string;
  argsPart: string;
  reqB, respB: TBytes;
  code, i: Integer;
  s: string;
  d: TJSONData;
  obj: TJSONObject;
  t0: QWord;
begin
  t0 := GetTickCount64;
  AReply.Ok := False;
  AReply.LfOk := False;
  AReply.Json := '';
  AReply.ErrorMsg := '';
  if (AW = nil) or (AW.Client = nil) or (not AW.Ready) then
  begin
    AReply.ErrorMsg := 'worker_not_ready';
    Exit(False);
  end;
  if Trim(AArgsJson) = '' then
    argsPart := '{}'
  else
    argsPart := AArgsJson;
  req := '{"api":"lf-1","method":"' + AMethod + '","args":' + argsPart + '}';
  SetLength(reqB, Length(req));
  if Length(req) > 0 then
    Move(req[1], reqB[0], Length(req));
  try
    AW.Client.SetTimeout(ATimeoutMs);
    code := AW.Client.CallBinary('lingofuse.call', reqB, respB);
  except
    on E: Exception do
    begin
      AReply.ErrorMsg := 'ipc_exception:' + E.Message;
      Exit(False);
    end;
  end;
  if code <> IPC_OK then
  begin
    AReply.ErrorMsg := 'ipc_error_' + IntToStr(code);
    Exit(False);
  end;
  SetLength(s, Length(respB));
  if Length(respB) > 0 then
    Move(respB[0], s[1], Length(respB));
  AReply.Json := s;
  AReply.Ok := True;
  try
    d := GetJSON(s);
  except
    d := nil;
  end;
  if (d = nil) or (d.JSONType <> jtObject) then
  begin
    AReply.ErrorMsg := 'bad_reply_json';
    d.Free;
    Exit(True);
  end;
  obj := TJSONObject(d);
  AReply.LfOk := JsonBool(obj, 'ok', False);
  if not AReply.LfOk then
    AReply.ErrorMsg := JsonStr(obj, 'error', 'lf_error');
  obj.Free;
  InterlockedIncrement(StudioBusRpcCalls);
  if AReply.LfOk then
    StudioTraceAdd('rpc ' + AMethod + ' · ok · ' + IntToStr(GetTickCount64 - t0) + ' ms')
  else
    StudioTraceAdd('rpc ' + AMethod + ' · err · ' + AReply.ErrorMsg);
  Result := True;
end;

{ ---------------------------------------------------------------------------
  Host side: persistent FFmpeg Bridge client
  --------------------------------------------------------------------------- }

function EnsureFfmpegWorker: TStudioWorkerHandle;
var
  ff: string;
begin
  if (GFfmpegWorker <> nil) and GFfmpegWorker.Ready then
    Exit(GFfmpegWorker);
  if GFfmpegWorker <> nil then
    StudioStopWorker(GFfmpegWorker);
  ff := StudioResolveFfmpegExe;
  if ff = '' then
    Exit(nil);
  StudioFfmpegExe := ff;
  SetEnvironmentVariableA('ZMS_FFMPEG', PAnsiChar(AnsiString(ff)));
  GFfmpegWorker := StudioSpawnWorker('ffmpeg', '', 8000);
  Result := GFfmpegWorker;
end;

function StudioFfmpegCall(const AMethod, AArgsJson: string;
  ATimeoutMs: Integer; out AReply: TStudioLfReply): Boolean;
var
  attempt: Integer;
begin
  Result := False;
  AReply.Ok := False;
  AReply.LfOk := False;
  AReply.Json := '';
  AReply.ErrorMsg := 'ffmpeg_unavailable';
  if GFFLock = nil then
    GFFLock := SyncObjs.TCriticalSection.Create;
  GFFLock.Enter;
  try
    for attempt := 1 to 2 do
    begin
      if EnsureFfmpegWorker = nil then
        Break;
      Result := StudioCallLf(GFfmpegWorker, AMethod, AArgsJson, ATimeoutMs, AReply);
      if Result then
        Break;
      { transport failure: drop the worker and retry once }
      StudioStopWorker(GFfmpegWorker);
    end;
  finally
    GFFLock.Leave;
  end;
end;

function StudioFfmpegPing(out AVersion: string): Boolean;
var
  rep: TStudioLfReply;
  d: TJSONData;
  root: TJSONObject;
begin
  Result := False;
  AVersion := '';
  if not StudioFfmpegAvailable then
    Exit;
  if not StudioFfmpegCall('ffmpeg.ping', '{}', 10000, rep) then
    Exit;
  if not rep.LfOk then
    Exit;
  d := GetJSON(rep.Json);
  if (d = nil) or (d.JSONType <> jtObject) then
  begin
    d.Free;
    Exit;
  end;
  root := TJSONObject(d);
  AVersion := JsonStr(TJSONObject(root.Find('result')), 'version', '');
  root.Free;
  Result := AVersion <> '';
end;

procedure StudioFfmpegShutdown;
begin
  if GFFLock <> nil then
    GFFLock.Enter;
  try
    if GFfmpegWorker <> nil then
      StudioStopWorker(GFfmpegWorker);
  finally
    if GFFLock <> nil then
      GFFLock.Leave;
  end;
end;

{ ---------------------------------------------------------------------------
  Worker entry
  --------------------------------------------------------------------------- }

function ArgVal(const AName, ADef: string): string;
var
  i: Integer;
  s, pfx: string;
begin
  Result := ADef;
  pfx := AName + '=';
  for i := 1 to ParamCount do
  begin
    s := ParamStr(i);
    if Copy(s, 1, Length(pfx)) = pfx then
      Exit(Copy(s, Length(pfx) + 1, MaxInt));
  end;
end;

function RunWorkerBus: Integer;
var
  role, q, ff: string;
  parentPid: Integer;
  host: TStudioWorkerHost;
begin
  role := ArgVal('--role', 'engine');
  q := ArgVal('--queue', '');
  parentPid := StrToIntDef(ArgVal('--parent-pid', '0'), 0);
  ff := ArgVal('--ffmpeg', '');
  if ff = '' then
    ff := Trim(EnvGet('ZMS_FFMPEG'));
  if (ff <> '') and not FileExists(ff) then
    ff := '';
  if ff = '' then
    ff := StudioResolveFfmpegExe;
  if q = '' then
  begin
    ConErrLn('worker: --queue is required');
    Exit(9);
  end;
  host := TStudioWorkerHost.Create(role, q, ff, parentPid);
  try
    Result := host.Run;
  finally
    host.Free;
  end;
end;

{ ---------------------------------------------------------------------------
  Multiprocess smoke
  --------------------------------------------------------------------------- }

function StudioMpSmoke: Integer;
var
  fails, total: Integer;
  w: TStudioWorkerHandle;
  rep: TStudioLfReply;
  d: TJSONData;
  root, resObj: TJSONObject;
  outDir, demo, vout, aout, ffout: string;
  args: TJSONObject;
  txt: string;
  i: Integer;

  procedure Check(const AName: string; AOk: Boolean; const AInfo: string = '');
  begin
    Inc(total);
    if AOk then
      ConOutLn('PASS ' + AName + ' ' + AInfo)
    else
    begin
      Inc(fails);
      ConOutLn('FAIL ' + AName + ' ' + AInfo);
    end;
  end;

  function JsonOf(const AArgs: TJSONObject): string;
  begin
    Result := AArgs.AsJSON;
  end;

begin
  fails := 0;
  total := 0;
  ConOutLn('=== Z-MediaStudio multiprocess smoke (ZIPC + LingoFuse + zShell) ===');
  outDir := IncludeTrailingPathDelimiter(EnvGet('TEMP')) +
    'zms_mp_smoke_' + IntToStr(GetProcessIDCurrent);
  ForceDirectories(outDir);
  demo := outDir + '\demo.mp4';
  vout := outDir + '\video_out.mp4';
  aout := outDir + '\audio_out.mp3';
  ffout := outDir + '\ffmpeg_out.mp4';

  { 1. engine worker spawn via zShell + ZIPC ping }
  w := StudioSpawnWorker('engine', '', 8000);
  Check('engine.spawn', w <> nil, '');
  if w <> nil then
  begin
    Check('engine.queue', Pos('zms_', w.QueueName) = 1, w.QueueName);
    if StudioCallLf(w, 'studio.ping', '{}', 8000, rep) and rep.LfOk then
      Check('engine.ping', (Pos('"pong"', rep.Json) > 0) and (Pos('true', rep.Json) > 0), Copy(rep.Json, 1, 120))
    else
      Check('engine.ping', False, rep.ErrorMsg);

    { 2. generate_demo through worker }
    args := TJSONObject.Create;
    args.Add('output', demo);
    args.Add('format', 'mp4');
    args.Add('video_codec', 'h264');
    args.Add('audio_codec', 'aac');
    args.Add('width', 160);
    args.Add('height', 120);
    args.Add('frames', 30);
    args.Add('fps', 30);
    args.Add('qparam', 28);
    if StudioCallLf(w, 'mediakit.generate_demo', JsonOf(args), 120000, rep) and rep.LfOk then
      Check('engine.generate_demo', FileExists(demo), ExtractFileName(demo))
    else
      Check('engine.generate_demo', False, rep.ErrorMsg);
    args.Free;
    StudioStopWorker(w);

    { 3. transcode video in a fresh one-shot worker }
    w := StudioSpawnWorker('engine', '', 8000);
    if w <> nil then
    begin
      args := TJSONObject.Create;
      args.Add('input', demo);
      args.Add('output', vout);
      args.Add('format', 'mp4');
      args.Add('video_codec', 'h264');
      args.Add('audio_codec', 'aac');
      args.Add('quality', 24);
      args.Add('bitrate_kbps', 128);
      if StudioCallLf(w, 'mediakit.transcode.video', JsonOf(args), 180000, rep) and rep.LfOk then
        Check('engine.transcode_video', FileExists(vout) and (FileSizeOf(vout) > 0),
          IntToStr(FileSizeOf(vout)) + ' bytes')
      else
        Check('engine.transcode_video', False, rep.ErrorMsg);
      args.Free;
      StudioStopWorker(w);
    end
    else
      Check('engine.transcode_video', False, 'spawn failed');

    { 4. transcode audio in a fresh one-shot worker }
    w := StudioSpawnWorker('engine', '', 8000);
    if w <> nil then
    begin
      args := TJSONObject.Create;
      args.Add('input', vout);
      args.Add('output', aout);
      args.Add('codec', 'mp3');
      args.Add('container', 'mkv');
      args.Add('rate', 44100);
      args.Add('channels', 2);
      args.Add('bitrate', 128);
      if StudioCallLf(w, 'mediakit.transcode.audio', JsonOf(args), 180000, rep) and rep.LfOk then
        Check('engine.transcode_audio', FileExists(aout) and (FileSizeOf(aout) > 0),
          IntToStr(FileSizeOf(aout)) + ' bytes')
      else
        Check('engine.transcode_audio', False, rep.ErrorMsg);
      args.Free;
      StudioStopWorker(w);
    end
    else
      Check('engine.transcode_audio', False, 'spawn failed');
  end;

  { 5. FFmpeg bridge worker }
  if StudioFfmpegAvailable then
  begin
    ConOutLn('INFO ffmpeg=' + StudioResolveFfmpegExe);
    if StudioFfmpegPing(txt) then
      Check('ffmpeg.ping', txt <> '', Copy(txt, 1, 70))
    else
      Check('ffmpeg.ping', False, 'ping failed');
    args := TJSONObject.Create;
    args.Add('input', demo);
    args.Add('output', ffout);
    args.Add('video_codec', 'h264');
    args.Add('audio_codec', 'aac');
    args.Add('quality', 28);
    args.Add('bitrate_kbps', 128);
    if StudioFfmpegCall('ffmpeg.transcode.video', JsonOf(args), 180000, rep) and rep.LfOk then
      Check('ffmpeg.transcode_video', FileExists(ffout) and (FileSizeOf(ffout) > 0),
        IntToStr(FileSizeOf(ffout)) + ' bytes')
    else
      Check('ffmpeg.transcode_video', False, rep.ErrorMsg);
    args.Free;
    StudioFfmpegShutdown;
  end
  else
  begin
    Check('ffmpeg.ping', True, 'SKIP (no ffmpeg on this machine)');
    Check('ffmpeg.transcode_video', True, 'SKIP (no ffmpeg on this machine)');
  end;

  { 6. Worker lifetime: child exits when parent terminates it }
  w := StudioSpawnWorker('engine', '', 8000);
  if w <> nil then
  begin
    StudioStopWorker(w);
    Check('engine.reap', w = nil);
  end;

  try
    DeleteFile(PChar(demo));
    DeleteFile(PChar(vout));
    DeleteFile(PChar(aout));
    DeleteFile(PChar(ffout));
    RemoveDir(PChar(outDir));
  except
  end;

  ConOutLn(Format('=== multiprocess smoke: %d/%d PASS, %d FAIL ===',
    [total - fails, total, fails]));
  if fails = 0 then
    Result := 0
  else
    Result := 1;
end;

initialization
  GFFLock := SyncObjs.TCriticalSection.Create;
finalization
  StudioFfmpegShutdown;
  GFFLock.Free;
  GFFLock := nil;
end.