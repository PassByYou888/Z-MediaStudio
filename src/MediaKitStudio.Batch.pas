{ Z-MediaStudio batch audio transcode queue.
  Owns the queue model (TBatchJobArray) and a worker thread that transcodes
  jobs one by one through MediaKitStudio.Core.OpTranscodeAudio and reports
  task-level progress back to the UI through Synchronize. }

unit MediaKitStudio.Batch;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, MediaKitStudio.Core;

type
  TBatchJobStatus = (bjsPending, bjsRunning, bjsDone, bjsFailed, bjsCancelled);

  TBatchJob = record
    InputFile: string;
    OutputFile: string;
    Codec: string;
    Container: string;
    SampleRate: Integer;
    Channels: Integer;
    BitrateKbps: Integer;
    Status: TBatchJobStatus;
    Summary: string;
  end;

  TBatchJobArray = array of TBatchJob;

  TBatchNotifyKind = (bnJobStart, bnJobDone, bnAllDone);
  TBatchNotifyEvent = procedure(Kind: TBatchNotifyKind; AIndex: Integer;
    AOk: Boolean; const AMsg: string) of object;

  TBatchTranscodeThread = class(TThread)
  private
    FJobs: TBatchJobArray;
    FCancel: Boolean;
    FOnNotify: TBatchNotifyEvent;
    FDone: Integer;
    FFailed: Integer;
    FCancelled: Integer;
    procedure Notify(Kind: TBatchNotifyKind; AIndex: Integer; AOk: Boolean;
      const AMsg: string);
  protected
    procedure Execute; override;
  public
    constructor Create(const AJobs: TBatchJobArray; AOnNotify: TBatchNotifyEvent);
    procedure RequestCancel;
    property Jobs: TBatchJobArray read FJobs;
    property DoneCount: Integer read FDone;
    property FailedCount: Integer read FFailed;
    property CancelledCount: Integer read FCancelled;
  end;

function BatchStatusText(AStatus: TBatchJobStatus): string;
function MakeBatchJob(const AInput, AOutput, ACodec, AContainer: string;
  ASampleRate, AChannels, ABitrateKbps: Integer): TBatchJob;

implementation

function BatchStatusText(AStatus: TBatchJobStatus): string;
begin
  case AStatus of
    bjsPending: Result := '等待中';
    bjsRunning: Result := '转码中…';
    bjsDone: Result := '完成';
    bjsFailed: Result := '失败';
    bjsCancelled: Result := '已取消';
  else
    Result := '';
  end;
end;

function MakeBatchJob(const AInput, AOutput, ACodec, AContainer: string;
  ASampleRate, AChannels, ABitrateKbps: Integer): TBatchJob;
begin
  Result.InputFile := AInput;
  Result.OutputFile := AOutput;
  Result.Codec := ACodec;
  Result.Container := AContainer;
  Result.SampleRate := ASampleRate;
  Result.Channels := AChannels;
  Result.BitrateKbps := ABitrateKbps;
  Result.Status := bjsPending;
  Result.Summary := '';
end;

constructor TBatchTranscodeThread.Create(const AJobs: TBatchJobArray;
  AOnNotify: TBatchNotifyEvent);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FJobs := Copy(AJobs);
  FOnNotify := AOnNotify;
  FCancel := False;
  FDone := 0;
  FFailed := 0;
  FCancelled := 0;
end;

procedure TBatchTranscodeThread.RequestCancel;
begin
  FCancel := True;
end;

procedure TBatchTranscodeThread.Notify(Kind: TBatchNotifyKind; AIndex: Integer;
  AOk: Boolean; const AMsg: string);
begin
  if Assigned(FOnNotify) then
    FOnNotify(Kind, AIndex, AOk, AMsg);
end;

procedure TBatchTranscodeThread.Execute;
var
  i: Integer;
  res: TStudioOutcome;
  msg: string;
begin
  for i := 0 to High(FJobs) do
  begin
    if FCancel then
    begin
      FJobs[i].Status := bjsCancelled;
      FJobs[i].Summary := '用户取消';
      Inc(FCancelled);
      Notify(bnJobDone, i, False, '已取消');
      Continue;
    end;
    FJobs[i].Status := bjsRunning;
    Notify(bnJobStart, i, True, '正在转码');
    try
      OpTranscodeAudio(FJobs[i].InputFile, FJobs[i].OutputFile,
        FJobs[i].Codec, FJobs[i].Container, FJobs[i].SampleRate,
        FJobs[i].Channels, FJobs[i].BitrateKbps, res);
      msg := res.Summary;
      if res.Ok then
      begin
        FJobs[i].Status := bjsDone;
        Inc(FDone);
      end
      else
      begin
        FJobs[i].Status := bjsFailed;
        Inc(FFailed);
      end;
    except
      on E: Exception do
      begin
        msg := '异常：' + E.Message;
        FJobs[i].Status := bjsFailed;
        Inc(FFailed);
      end;
    end;
    FJobs[i].Summary := msg;
    Notify(bnJobDone, i, FJobs[i].Status = bjsDone, msg);
  end;
  msg := Format('队列结束：成功 %d · 失败 %d · 取消 %d · 共 %d 项',
    [FDone, FFailed, FCancelled, Length(FJobs)]);
  Notify(bnAllDone, -1, FFailed = 0, msg);
end;

end.