{ Background media worker thread for the Z-MediaStudio rendered shell.
  Runs video transcode, audio transcode, stream push or stream pull through
  the same Core operations used by CLI and MCP, and marshals progress / final
  outcome back to the UI thread through Synchronize. }

unit MediaKitStudio.Tasks;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs,
  MediaKitStudio.Core;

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
    procedure SyncProgress;
    procedure SyncDone;
    procedure HandleProgress(APercent: Integer; const AStage: string);
    procedure UpdateProgress(APercent: Integer; const AStage: string);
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

implementation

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
  pct: Integer;
  stage: string;
begin
  FOutcome.Ok := False;
  FOutcome.Summary := '任务未开始';
  FOutcome.Detail := '';
  FOutcome.OutputFile := FParams.OutputFile;
  FOutcome.OutputBytes := 0;
  try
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
  except
    on E: Exception do
    begin
      FOutcome.Ok := False;
      FOutcome.Summary := '任务异常: ' + E.Message;
      FOutcome.Detail := E.ClassName;
    end;
  end;
  if FCancel and (not FOutcome.Ok) and (FOutcome.Summary = '') then
    FOutcome.Summary := '已取消';
  pct := 100;
  stage := FOutcome.Summary;
  FLastPct := pct;
  FLastStage := stage;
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

end.