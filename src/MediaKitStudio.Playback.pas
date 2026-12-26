{ Shared native playback controller built on Z-MediaKit TContainerPlayer.
  Used by the rendered desktop shell and the MCP tools so both see one player. }

unit MediaKitStudio.Playback;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, SyncObjs,
  Z.Core, Z.MemoryRaster,
  MediaKit.Container.Types, MediaKit.Player;

type
  TStudioPlaybackState = record
    Opened: Boolean;
    FileName: string;
    LastError: string;
    State: TContainerPlayerState;
    HasVideo: Boolean;
    HasAudio: Boolean;
    Width: Integer;
    Height: Integer;
    VideoCodec: string;
    AudioCodec: string;
    DurationSeconds: Double;
    PositionSeconds: Double;
    DecodedVideoFrames: Integer;
    AudioFrameCount: Int64;
    AudioSampleRate: Integer;
    AudioChannels: Integer;
    Volume: Single;
    InfoText: string;
  end;

  TStudioPlayback = class
  private
    FPlayer: TContainerPlayer;
    FLock: TCriticalSection;
    function BuildStateLocked: TStudioPlaybackState;
  public
    constructor Create;
    destructor Destroy; override;
    function OpenFile(const AFileName: string; out AErr: string): Boolean;
    procedure Close;
    function Play(out AErr: string): Boolean;
    procedure Pause;
    procedure Stop;
    function Seek(ASeconds: Double; out AErr: string): Boolean;
    procedure SetVolume(AValue: Single);
    procedure Update;
    function Snapshot: TStudioPlaybackState;
    procedure Lock;
    procedure Unlock;
    function CurrentFrame: TMRaster;
    property Player: TContainerPlayer read FPlayer;
  end;

function SharedPlayback: TStudioPlayback;

implementation

uses
  Math;

var
  GPlayback: TStudioPlayback = nil;

function SharedPlayback: TStudioPlayback;
begin
  if GPlayback = nil then
    GPlayback := TStudioPlayback.Create;
  Result := GPlayback;
end;

constructor TStudioPlayback.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FPlayer := TContainerPlayer.Create;
end;

destructor TStudioPlayback.Destroy;
begin
  FPlayer.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TStudioPlayback.Lock;
begin
  FLock.Enter;
end;

procedure TStudioPlayback.Unlock;
begin
  FLock.Leave;
end;

function TStudioPlayback.CurrentFrame: TMRaster;
begin
  Result := FPlayer.CurrentFrame;
end;

function TStudioPlayback.BuildStateLocked: TStudioPlaybackState;
var
  vi, ai: TContainerTrackInfo;
  s: string;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Opened := FPlayer.State <> cpsClosed;
  Result.FileName := FPlayer.FileName;
  Result.LastError := FPlayer.LastError;
  Result.State := FPlayer.State;
  Result.HasVideo := FPlayer.HasVideo;
  Result.HasAudio := FPlayer.HasAudio;
  Result.Width := FPlayer.VideoWidth;
  Result.Height := FPlayer.VideoHeight;
  Result.DurationSeconds := FPlayer.DurationSeconds;
  Result.PositionSeconds := FPlayer.PositionSeconds;
  Result.DecodedVideoFrames := FPlayer.DecodedVideoFrameCount;
  Result.AudioFrameCount := FPlayer.AudioFrameCount;
  Result.AudioSampleRate := FPlayer.AudioSampleRate;
  Result.AudioChannels := FPlayer.AudioChannels;
  Result.Volume := FPlayer.Volume;
  if FPlayer.HasVideo then
  begin
    vi := FPlayer.VideoInfo;
    Result.VideoCodec := CodecKindName(vi.Codec);
  end;
  if FPlayer.HasAudio then
  begin
    ai := FPlayer.AudioInfo;
    Result.AudioCodec := CodecKindName(ai.Codec);
  end;
  s := '';
  if Result.HasVideo then
    s := Format('视频 %s %dx%d · %d 帧', [Result.VideoCodec, Result.Width,
      Result.Height, Result.DecodedVideoFrames]);
  if Result.HasAudio then
  begin
    if s <> '' then s := s + ' · ';
    s := s + Format('音频 %s %d Hz · %d 声道', [Result.AudioCodec,
      Result.AudioSampleRate, Result.AudioChannels]);
  end;
  if s = '' then
    s := Result.LastError;
  Result.InfoText := s;
end;

function TStudioPlayback.OpenFile(const AFileName: string; out AErr: string): Boolean;
begin
  AErr := '';
  FLock.Enter;
  try
    Result := FPlayer.OpenFile(AFileName);
    if not Result then
      AErr := FPlayer.LastError;
  finally
    FLock.Leave;
  end;
end;

procedure TStudioPlayback.Close;
begin
  FLock.Enter;
  try
    FPlayer.Close;
  finally
    FLock.Leave;
  end;
end;

function TStudioPlayback.Play(out AErr: string): Boolean;
begin
  AErr := '';
  FLock.Enter;
  try
    Result := FPlayer.Play;
    if not Result then
      AErr := FPlayer.LastError;
  finally
    FLock.Leave;
  end;
end;

procedure TStudioPlayback.Pause;
begin
  FLock.Enter;
  try
    FPlayer.Pause;
  finally
    FLock.Leave;
  end;
end;

procedure TStudioPlayback.Stop;
begin
  FLock.Enter;
  try
    FPlayer.Stop;
  finally
    FLock.Leave;
  end;
end;

function TStudioPlayback.Seek(ASeconds: Double; out AErr: string): Boolean;
begin
  AErr := '';
  FLock.Enter;
  try
    Result := FPlayer.Seek(ASeconds);
    if not Result then
      AErr := FPlayer.LastError;
  finally
    FLock.Leave;
  end;
end;

procedure TStudioPlayback.SetVolume(AValue: Single);
begin
  FLock.Enter;
  try
    FPlayer.Volume := Max(0, Min(1, AValue));
  finally
    FLock.Leave;
  end;
end;

procedure TStudioPlayback.Update;
begin
  FLock.Enter;
  try
    if FPlayer.State in [cpsPlaying, cpsPaused, cpsEnded] then
      FPlayer.Update;
  finally
    FLock.Leave;
  end;
end;

function TStudioPlayback.Snapshot: TStudioPlaybackState;
begin
  FLock.Enter;
  try
    Result := BuildStateLocked;
  finally
    FLock.Leave;
  end;
end;

finalization
  GPlayback.Free;

end.