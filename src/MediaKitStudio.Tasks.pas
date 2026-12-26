{ Background media worker thread for the Z-MediaStudio rendered shell.
  Runs video transcode, audio transcode, stream push or stream pull through
  the same Core operations used by CLI and MCP, and marshals progress / final
  outcome back to the UI thread through Synchronize. }

unit MediaKitStudio.Tasks;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, fpjson, jsonparser,
  MediaKitStudio.Core, MediaKitStudio.ProcessBus;

type
  TStudioTaskKind = (tskVideoTranscode, tskAudioTranscode, tskStreamPush, tskStreamPull);

  TStudioTaskParams = record
    Kind: TStudioTaskKind;
    Title: string;
    InputFile: string;
    OutputFile: string;
    FormatStr: string;
    VideoCodec: string;
    AudioCodec: string;
    Quality: Integer;
    BitrateKbps: Integer;
    SampleRate: Integer;
    Channels: Integer;
    Protocol: string;
    Url: string;
    Realtime: Boolean;
    DurationSeconds: Integer;
    TimeoutMs: Integer;
    Backend: string;   { '' / 'process' = multiprocess (default); 'native' = in-process }
  end;

  TStudioTaskDoneEvent = procedure(AOk: Boolean; const ASummary, ADetail,
    AOutputFile: string; AOutputBytes: Int64) of object;

  TStudioTaskThread = class(TThread)
  private
    FParams: TStudioTaskParams;
    FOnProgress: TStudioProgressProc;
    FOnDone: TStudioTaskDoneEvent;
    FCancel: Boolean;
    FLastPct: Integer;
    FLastStage: string;
    FDone: Boolean;
    FOutcome: TStudioOutcome;
    FWorker: TStudioWorkerHandle;
    procedure SyncProgress;
    procedure SyncDone;
    procedure HandleProgress(APercent: Integer; const AStage: string);
    procedure UpdateProgress(APercent: Integer; const AStage: string);
    function BuildEngineCall(out AMethod, AArgsJson: string): Boolean;
    function RunViaEngineWorker(const AMethod, AArgsJson: string;
      out R: TStudioOutcome; out AErr: string): Boolean;
    function RunViaFfmpeg(AVideo: Boolean): Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(const AParams: TStudioTaskParams;
      AOnProgress: TStudioProgressProc; AOnDone: TStudioTaskDoneEvent);
    procedure RequestCancel;
    property Params: TStudioTaskParams read FParams;
    property LastPercent: Integer read FLastPct;
    property LastStage: string read FLastStage;
    property Done: Boolean read FDone;
    property Outcome: TStudioOutcome read FOutcome;
  end;

function MakeVideoTask(const AInput, AOutput, AFormatStr, AVideoCodec,
  AAudioCodec: string; AQuality, ABitrateKbps: Integer): TStudioTaskParams;
function MakeAudioTask(const AInput, AOutput, ACodec, AContainer: string;
  AQuality, ABitrateKbps: Integer): TStudioTaskParams;
function MakePushTask(const AProtocol, AUrl, AInput: string;
  ARealtime: Boolean; ATimeoutMs: Integer): TStudioTaskParams;
function MakePullTask(const AProtocol, AUrl, AOutput: string;
  ADurationSeconds, ATimeoutMs: Integer): TStudioTaskParams;
function StudioTaskSmoke: Integer;

implementation

uses
  MediaKitStudio.ConsoleIO;

function MakeVideoTask(const AInput, AOutput, AFormatStr, AVideoCodec,
  AAudioCodec: string; AQuality, ABitrateKbps: Integer): TStudioTaskParams;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Kind := tskVideoTranscode;
  Result.Title := '视频转码 · ' + ExtractFileName(AInput);
  Result.InputFile := AInput;
  Result.OutputFile := AOutput;
  Result.FormatStr := AFormatStr;
  Result.VideoCodec := AVideoCodec;
  Result.AudioCodec := AAudioCodec;
  Result.Quality := AQuality;
  Result.BitrateKbps := ABitrateKbps;
end;

function MakeAudioTask(const AInput, AOutput, ACodec, AContainer: string;
  AQuality, ABitrateKbps: Integer): TStudioTaskParams;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Kind := tskAudioTranscode;
  Result.Title := '音频转码 · ' + ExtractFileName(AInput);
  Result.InputFile := AInput;
  Result.OutputFile := AOutput;
  Result.AudioCodec := ACodec;
  Result.FormatStr := AContainer;
  Result.Quality := AQuality;
  Result.BitrateKbps := ABitrateKbps;
end;

function MakePushTask(const AProtocol, AUrl, AInput: string;
  ARealtime: Boolean; ATimeoutMs: Integer): TStudioTaskParams;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Kind := tskStreamPush;
  Result.Title := UpperCase(AProtocol) + ' 推流 · ' + ExtractFileName(AInput);
  Result.Protocol := AProtocol;
  Result.Url := AUrl;
  Result.InputFile := AInput;
  Result.Realtime := ARealtime;
  Result.TimeoutMs := ATimeoutMs;
end;

function MakePullTask(const AProtocol, AUrl, AOutput: string;
  ADurationSeconds, ATimeoutMs: Integer): TStudioTaskParams;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Kind := tskStreamPull;
  Result.Title := UpperCase(AProtocol) + ' 拉流 · ' + AUrl;
  Result.Protocol := AProtocol;
  Result.Url := AUrl;
  Result.OutputFile := AOutput;
  Result.DurationSeconds := ADurationSeconds;
  Result.TimeoutMs := ATimeoutMs;
end;

constructor TStudioTaskThread.Create(const AParams: TStudioTaskParams;
  AOnProgress: TStudioProgressProc; AOnDone: TStudioTaskDoneEvent);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FParams := AParams;
  FOnProgress := AOnProgress;
  FOnDone := AOnDone;
  FCancel := False;
  FLastPct := -1;
  FLastStage := '';
  FDone := False;
end;

procedure TStudioTaskThread.RequestCancel;
begin
  FCancel := True;
  if FWorker <> nil then
  begin
    try
      FWorker.Terminate;
    except
    end;
  end;
end;

function TStudioTaskThread.BuildEngineCall(out AMethod, AArgsJson: string): Boolean;
var
  a: TJSONObject;
begin
  Result := True;
  AMethod := '';
  AArgsJson := '{}';
  a := TJSONObject.Create;
  try
    case FParams.Kind of
      tskVideoTranscode:
        begin
          AMethod := 'mediakit.transcode.video';
          a.Add('input', FParams.InputFile);
          a.Add('output', FParams.OutputFile);
          a.Add('format', FParams.FormatStr);
          a.Add('video_codec', FParams.VideoCodec);
          a.Add('audio_codec', FParams.AudioCodec);
          a.Add('quality', FParams.Quality);
          a.Add('bitrate_kbps', FParams.BitrateKbps);
        end;
      tskAudioTranscode:
        begin
          AMethod := 'mediakit.transcode.audio';
          a.Add('input', FParams.InputFile);
          a.Add('output', FParams.OutputFile);
          a.Add('codec', FParams.AudioCodec);
          a.Add('container', FParams.FormatStr);
          a.Add('rate', FParams.SampleRate);
          a.Add('channels', FParams.Channels);
          a.Add('bitrate', FParams.BitrateKbps);
        end;
      tskStreamPush:
        begin
          AMethod := 'mediakit.stream.push';
          a.Add('protocol', FParams.Protocol);
          a.Add('url', FParams.Url);
          a.Add('input', FParams.InputFile);
          a.Add('realtime', FParams.Realtime);
          a.Add('timeout_ms', FParams.TimeoutMs);
        end;
      tskStreamPull:
        begin
          AMethod := 'mediakit.stream.pull';
          a.Add('protocol', FParams.Protocol);
          a.Add('url', FParams.Url);
          a.Add('output', FParams.OutputFile);
          a.Add('duration_seconds', FParams.DurationSeconds);
          a.Add('timeout_ms', FParams.TimeoutMs);
        end;
    else
      Result := False;
    end;
    AArgsJson := a.AsJSON;
  finally
    a.Free;
  end;
end;

function TStudioTaskThread.RunViaEngineWorker(const AMethod, AArgsJson: string;
  out R: TStudioOutcome; out AErr: string): Boolean;
var
  w: TStudioWorkerHandle;
  rep: TStudioLfReply;
  d: TJSONData;
  root, res: TJSONObject;
begin
  Result := False;
  R := InitOutcome('子进程未返回结果');
  AErr := '';
  w := StudioSpawnWorker('engine', '', 8000);
  if w = nil then
  begin
    AErr := 'engine worker spawn failed (z_ipc / zShell unavailable)';
    Exit;
  end;
  FWorker := w;
  try
    if FCancel then
    begin
      AErr := 'cancelled before call';
      Exit;
    end;
    if not StudioCallLf(w, AMethod, AArgsJson, 1800000, rep) then
    begin
      AErr := 'ipc: ' + rep.ErrorMsg;
      Exit;
    end;
    if not rep.LfOk then
    begin
      AErr := 'lf: ' + rep.ErrorMsg;
      Exit;
    end;
    d := nil;
    try
      d := GetJSON(rep.Json);
    except
      d := nil;
    end;
    if (d = nil) or (d.JSONType <> jtObject) then
    begin
      AErr := 'bad worker reply';
      d.Free;
      Exit;
    end;
    root := TJSONObject(d);
    try
      res := nil;
      if root.Find('result') <> nil then
        res := TJSONObject(root.Find('result'));
      if res = nil then
        AErr := 'missing result object'
      else
      begin
        OutcomeFromJSON(res, R);
        Result := True;
      end;
    finally
      root.Free;
    end;
  finally
    FWorker := nil;
    StudioStopWorker(w);
  end;
end;

function TStudioTaskThread.RunViaFfmpeg(AVideo: Boolean): Boolean;
var
  a: TJSONObject;
  rep: TStudioLfReply;
  d: TJSONData;
  root, res: TJSONObject;
  method, tail, ff: string;
  okFlag: Boolean;
begin
  Result := False;
  ff := StudioResolveFfmpegExe;
  if ff = '' then
  begin
    FOutcome.Ok := False;
    FOutcome.Summary := '未找到 ffmpeg.exe';
    FOutcome.Detail := '请把 ffmpeg.exe 放到程序目录，或用 --ffmpeg=<路径> 指定 FFmpeg 可执行文件';
    Exit;
  end;
  a := TJSONObject.Create;
  try
    a.Add('input', FParams.InputFile);
    a.Add('output', FParams.OutputFile);
    if AVideo then
    begin
      method := 'ffmpeg.transcode.video';
      a.Add('video_codec', FParams.VideoCodec);
      a.Add('audio_codec', FParams.AudioCodec);
      a.Add('quality', FParams.Quality);
      a.Add('bitrate_kbps', FParams.BitrateKbps);
    end
    else
    begin
      method := 'ffmpeg.transcode.audio';
      a.Add('codec', FParams.AudioCodec);
      a.Add('container', FParams.FormatStr);
      a.Add('rate', FParams.SampleRate);
      a.Add('channels', FParams.Channels);
      a.Add('bitrate', FParams.BitrateKbps);
    end;
    UpdateProgress(20, 'FFmpeg 桥接子进程转码中…');
    if not StudioFfmpegCall(method, a.AsJSON, 900000, rep) then
    begin
      FOutcome.Ok := False;
      FOutcome.Summary := 'FFmpeg 桥接失败';
      FOutcome.Detail := rep.ErrorMsg;
      Exit;
    end;
    if not rep.LfOk then
    begin
      FOutcome.Ok := False;
      FOutcome.Summary := 'FFmpeg 转码失败';
      FOutcome.Detail := rep.ErrorMsg;
      Exit;
    end;
    okFlag := False;
    tail := '';
    d := GetJSON(rep.Json);
    if (d <> nil) and (d.JSONType = jtObject) then
    begin
      root := TJSONObject(d);
      try
        res := nil;
        if root.Find('result') <> nil then
          res := TJSONObject(root.Find('result'));
        if res <> nil then
        begin
          if res.Find('ok') <> nil then
            okFlag := res.Find('ok').AsBoolean;
          if res.Find('log_tail') <> nil then
            tail := res.Find('log_tail').AsString;
        end;
      finally
        root.Free;
      end;
    end;
    FOutcome.Ok := okFlag;
    FOutcome.OutputFile := FParams.OutputFile;
    FOutcome.OutputBytes := FileSizeOf(FParams.OutputFile);
    if okFlag then
      FOutcome.Summary := 'FFmpeg 转码完成 · ' + ExtractFileName(FParams.OutputFile) +
        ' · ' + IntToStr(FOutcome.OutputBytes) + ' 字节'
    else
      FOutcome.Summary := 'FFmpeg 转码失败';
    FOutcome.Detail := ExtractFileName(ff) + ' | ' + tail;
    Result := okFlag;
  finally
    a.Free;
  end;
end;

procedure TStudioTaskThread.SyncProgress;
begin
  { UI polls LastPercent/LastStage; kept for compatibility. }
end;

procedure TStudioTaskThread.SyncDone;
begin
  { UI polls Done/Outcome; kept for compatibility. }
end;

procedure TStudioTaskThread.Execute;
var
  method, ajs, nativeErr: string;
  R: TStudioOutcome;
  isTranscode: Boolean;
begin
  FOutcome.Ok := False;
  FOutcome.Summary := '任务未开始';
  FOutcome.Detail := '';
  FOutcome.OutputFile := FParams.OutputFile;
  FOutcome.OutputBytes := 0;
  isTranscode := FParams.Kind in [tskVideoTranscode, tskAudioTranscode];
  try
    if SameText(FParams.Backend, 'native') then
    begin
      { Legacy in-process backend, kept only for diagnostics (--native-tasks). }
      case FParams.Kind of
        tskVideoTranscode:
          OpTranscodeVideo(FParams.InputFile, FParams.OutputFile, FParams.FormatStr,
            FParams.VideoCodec, FParams.AudioCodec, FParams.Quality,
            FParams.BitrateKbps, @HandleProgress, @FCancel, FOutcome);
        tskAudioTranscode:
          begin
            UpdateProgress(8, '解码音频并准备 PCM…');
            OpTranscodeAudio(FParams.InputFile, FParams.OutputFile,
              FParams.AudioCodec, FParams.FormatStr, FParams.SampleRate,
              FParams.Channels, FParams.BitrateKbps, FOutcome);
            if FOutcome.Ok then
              UpdateProgress(100, FOutcome.Summary);
          end;
        tskStreamPush:
          OpStreamPush(FParams.Protocol, FParams.Url, FParams.InputFile,
            FParams.Realtime, FParams.TimeoutMs, @HandleProgress,
            nil, @FCancel, FOutcome);
        tskStreamPull:
          OpStreamPull(FParams.Protocol, FParams.Url, FParams.OutputFile,
            FParams.DurationSeconds, FParams.TimeoutMs, @HandleProgress,
            nil, @FCancel, FOutcome);
      end;
    end
    else
    begin
      { v3 default: every heavy media task runs in a dedicated worker process,
        spawned via zShell and driven over ZIPC with LingoFuse RPC. }
      UpdateProgress(5, '已提交媒体子进程（ZIPC · LingoFuse · zShell）…');
      if isTranscode and (StudioFfmpegModeNorm = 'always') then
      begin
        RunViaFfmpeg(FParams.Kind = tskVideoTranscode);
        if FOutcome.Ok then
          UpdateProgress(90, '美化输出…');
      end
      else
      begin
        if not BuildEngineCall(method, ajs) then
          raise Exception.Create('未知任务类型');
        if RunViaEngineWorker(method, ajs, R, nativeErr) then
          FOutcome := R
        else
        begin
          FOutcome.Ok := False;
          FOutcome.Summary := '媒体子进程执行失败';
          FOutcome.Detail := nativeErr;
        end;
        if FCancel and (not FOutcome.Ok) then
          FOutcome.Summary := '已取消'
        else if (not FOutcome.Ok) and isTranscode and
          (StudioFfmpegModeNorm = 'auto') and StudioFfmpegAvailable then
        begin
          nativeErr := Trim(FOutcome.Summary + ' ' + FOutcome.Detail);
          FOutcome.OutputFile := FParams.OutputFile;
          UpdateProgress(20, '原生子进程未成功，切换 FFmpeg 桥接…');
          if RunViaFfmpeg(FParams.Kind = tskVideoTranscode) then
            FOutcome.Detail := 'native_error=' + nativeErr + ' | ' + FOutcome.Detail + ' | fallback: native failed → ffmpeg'
          else
            FOutcome.Detail := FOutcome.Detail + ' | native: ' + nativeErr;
        end;
      end;
    end;
  except
    on E: Exception do
    begin
      FOutcome.Ok := False;
      FOutcome.Summary := '任务异常: ' + E.Message;
      FOutcome.Detail := E.ClassName;
    end;
  end;
  if FCancel and (not FOutcome.Ok) then
    FOutcome.Summary := '已取消';
  FLastPct := 100;
  FLastStage := FOutcome.Summary;
  FDone := True;
end;

procedure TStudioTaskThread.HandleProgress(APercent: Integer; const AStage: string);
begin
  if FLastPct = APercent then
    if SameText(FLastStage, AStage) then
      Exit;
  FLastPct := APercent;
  FLastStage := AStage;
end;

procedure TStudioTaskThread.UpdateProgress(APercent: Integer; const AStage: string);
begin
  HandleProgress(APercent, AStage);
end;

function StudioTaskSmoke: Integer;
var
  dir, demo, vout, aout, fout, fbout, savedMode: string;
  okCount, failCount, i: Integer;
  R: TStudioOutcome;

  procedure Check(const AName: string; AOk: Boolean; const ADetail: string);
  begin
    if AOk then
    begin
      Inc(okCount);
      ConOutLn('PASS ' + AName + ' ' + ADetail);
    end
    else
    begin
      Inc(failCount);
      ConOutLn('FAIL ' + AName + ' ' + ADetail);
    end;
  end;

  function RunOne(const P: TStudioTaskParams; out AOut: TStudioOutcome): Boolean;
  var
    t: TStudioTaskThread;
  begin
    t := TStudioTaskThread.Create(P, nil, nil);
    try
      t.Start;
      t.WaitFor;
      AOut := t.Outcome;
      Result := AOut.Ok;
    finally
      t.Free;
    end;
  end;

begin
  okCount := 0;
  failCount := 0;
  ConOutLn('=== Z-MediaStudio task smoke (multiprocess tasks + FFmpeg bridge) ===');
  dir := IncludeTrailingPathDelimiter(GetTempDir) + 'zms_task_smoke';
  ForceDirectories(dir);
  demo := dir + '\demo.mp4';
  vout := dir + '\v_h264.mkv';
  aout := dir + '\a_mp3.mp3';
  fout := dir + '\v_ffmpeg.mp4';
  fbout := dir + '\v_fallback.mp4';
  for i := 1 to 1 do
  begin
    if FileExists(demo) then DeleteFile(PChar(demo));
  end;
  if FileExists(vout) then DeleteFile(PChar(vout));
  if FileExists(aout) then DeleteFile(PChar(aout));
  if FileExists(fout) then DeleteFile(PChar(fout));
  if FileExists(fbout) then DeleteFile(PChar(fbout));

  savedMode := StudioFfmpegMode;
  try
    { 1) source clip }
    OpGenerateDemo(demo, 'mp4', 'h264', 'aac', 96, 64, 30, 30, 28, R);
    Check('source.generate_demo', R.Ok and FileExists(demo), IntToStr(FileSizeOf(demo)) + ' bytes');

    { 2) video transcode in worker process (native engine) }
    if RunOne(MakeVideoTask(demo, vout, 'mkv', 'h265', 'opus', 27, 96), R) then
      Check('task.video_transcode.process', FileExists(vout),
        'worker pid reply: ' + R.Summary + ' ' + IntToStr(FileSizeOf(vout)) + ' bytes')
    else
      Check('task.video_transcode.process', False, R.Summary + ' ' + R.Detail);

    { 3) audio transcode in worker process }
    if RunOne(MakeAudioTask(demo, aout, 'mp3', 'auto', 0, 128), R) then
      Check('task.audio_transcode.process', FileExists(aout) and (Pos('FFmpeg', R.Summary) = 0),
        R.Summary + ' | ' + StringReplace(Copy(R.Detail, 1, 260), #10, ' ; ', [rfReplaceAll]))
    else
      Check('task.audio_transcode.process', False, R.Summary + ' | ' + StringReplace(Copy(R.Detail, 1, 400), #10, ' ; ', [rfReplaceAll]));

    { 4) FFmpeg backend: always }
    StudioFfmpegMode := 'always';
    if RunOne(MakeVideoTask(demo, fout, 'mp4', 'h264', 'aac', 28, 96), R) then
      Check('task.video_transcode.ffmpeg_always', FileExists(fout) and (Pos('FFmpeg', R.Summary) > 0),
        R.Summary + ' ' + IntToStr(FileSizeOf(fout)) + ' bytes')
    else
      Check('task.video_transcode.ffmpeg_always', False, R.Summary + ' ' + R.Detail);

    { 5) FFmpeg backend: auto fallback when native engine rejects the request }
    StudioFfmpegMode := 'auto';
    if RunOne(MakeVideoTask(demo, fbout, 'mp4', 'vp9', 'aac', 28, 96), R) then
      Check('task.video_transcode.auto_fallback', FileExists(fbout) and (Pos('fallback', R.Detail) > 0),
        R.Summary + ' ' + IntToStr(FileSizeOf(fbout)) + ' bytes')
    else
      Check('task.video_transcode.auto_fallback', False, R.Summary + ' ' + R.Detail);

    { 6) FFmpeg backend: off must not fall back }
    StudioFfmpegMode := 'off';
    if RunOne(MakeVideoTask(demo, dir + '\v_off.mp4', 'mp4', 'vp9', 'aac', 28, 96), R) then
      Check('task.video_transcode.ffmpeg_off', False, 'unexpected success ' + R.Summary)
    else
      Check('task.video_transcode.ffmpeg_off', Pos('fallback', R.Detail) = 0, R.Summary);
  finally
    StudioFfmpegMode := savedMode;
  end;

  ConOutLn('=== task smoke: ' + IntToStr(okCount) + '/' + IntToStr(okCount + failCount) +
    ' PASS, ' + IntToStr(failCount) + ' FAIL ===');
  if failCount = 0 then
    Result := 0
  else
    Result := 1;
end;

end.