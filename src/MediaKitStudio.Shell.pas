unit MediaKitStudio.Shell;

{ Z-MediaStudio 3.0 rendered shell: every visible pixel is painted onto a
  GDI+ surface; LCL only provides the host window, a PaintBox, one hidden
  TEdit for text input and file dialogs. Pages: overview, player, convert,
  stream, process (v3 multiprocess bus), MCP / Agent, about.
  Colours come from MediaKitStudio.Theme (semantic tokens, light/dark). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Graphics, Controls, Forms, Dialogs, StdCtrls,
  Clipbrd, LCLType, Windows,
  Z.Core, Z.MemoryRaster, MediaKit.Container.Types, MediaKit.Player,
  MediaKitStudio.Core, MediaKitStudio.Stream, MediaKitStudio.Playback,
  MediaKitStudio.Tasks, MediaKitStudio.Mcp, MediaKitStudio.Render,
  MediaKitStudio.Theme;

type
  TShellPage = (spOverview, spPlayer, spConvert, spStream, spProcess, spMcp, spAbout);

  TQueueStatus = (qsPending, qsRunning, qsDone, qsFailed, qsCancelled);
  TQueueItem = record
    InputFile, OutputFile: string;
    Codec, Container: string;
    SampleRate, Channels, Bitrate: Integer;
    Status: TQueueStatus;
    Summary: string;
    OutputBytes: Int64;
  end;

  THitRect = record
    Id: string;
    X, Y, W, H: Integer;
  end;

  TTheme = TStudioPalette;

  TMediaShell = class
  private
    FHost: TControl;
    FEdit: TEdit;
    FDlgOpen: TOpenDialog;
    FDlgSave: TSaveDialog;
    FSurface: TMediaSurface;
    FWidth, FHeight: Integer;
    FPage: TShellPage;
    FConvTab: Integer;
    FStreamTab: Integer;
    FTheme: TTheme;
    FFields: TStringList;
    FQueue: array of TQueueItem;
    FLogs: TStringList;
    FMuxLogs: TStringList;
    FMcpLogs: TStringList;
    FHits: array of THitRect;
    FRects: TStringList;
    FActiveEdit: string;
    FDragId: string;
    FToast: string;
    FToastUntil: QWord;
    FLastSummary: string;
    FLastDetail: string;
    FLastOutput: string;
    FLastBytes: Int64;
    FLastOK: Boolean;
    FLastResultKind: string;
    FTask: TStudioTaskThread;
    FTaskKind: TStudioTaskKind;
    FTaskQueueIdx: Integer;
    FTaskStartedAt: QWord;
    FBatchRunning: Boolean;
    FMCPCore: TStudioMcpCore;
    FMCPHttp: TStudioMcpHttpServer;
    FMcpStartErrors: string;
    FLastLogPoll: QWord;
    FStreamLog: TStringList;
    FLastFrameCode: Integer;
    FLastFrameW, FLastFrameH: Integer;
    FLastFrameBits: Pointer;
    FLastFrameTick: QWord;
    FNeedFrameCopy: Boolean;
    FShotDemo: string;
    FShotDemoAt: QWord;
    FShotHold: QWord;
    FAboutLinks: TStringList;
    function FVal(const AId, ADef: string): string;
    procedure SetF(const AId, AValue: string);
    function FInt(const AId: string; ADef: Integer): Integer;
    function FBool(const AId: string; ADef: Boolean): Boolean;
    function IsDark: Boolean;
    procedure SetTheme(ADark: Boolean);
    procedure AddLog(AList: TStringList; const ALine: string; AMax: Integer = 120);
    procedure AddLogRaw(AList: TStringList; const ALine: string; AMax: Integer = 120);
    procedure LogEvent(const ALine: string);
    procedure Toast(const AMsg: string);
    procedure Hit(const AId: string; AX, AY, AW, AH: Integer);
    function FindHit(AX, AY: Integer): string;
    procedure SetRect(const AId: string; AX, AY, AW, AH: Integer);
    function GetRect(const AId: string; out R: TRect): Boolean;
    procedure BeginEdit(const AId: string);
    procedure CommitEdit(ACancel: Boolean = False);
    procedure SetActivePage(APage: TShellPage);
    procedure RefreshTheme;
    procedure Invalidate;
    { drawing primitives }
    procedure Rect(X, Y, W, H: Integer; C: TMediaColor);
    procedure Card(X, Y, W, H: Integer; AColor: TMediaColor; ARadius: Single = 12);
    procedure Txt(const S: string; X, Y, W: Integer; SizePx: Single; C: TMediaColor;
      Bold: Boolean = False; Align: TMediaTextAlign = maLeft; Ellipsis: Boolean = False);
    procedure Field(AId: string; X, Y, W: Integer; const ALabel, APlaceholder: string;
      AReadOnly: Boolean = False; ASecret: Boolean = False);
    procedure Button(const AId, ALabel: string; X, Y, W, H: Integer;
      AKind: Integer = 0; AEnabled: Boolean = True);
    procedure Pill(const AId, ALabel: string; X, Y, W: Integer; AActive: Boolean;
      AEnabled: Boolean = True);
    procedure Toggle(const AId: string; X, Y: Integer; AOn: Boolean; const ALabel: string);
    procedure Slider(const AId: string; X, Y, W: Integer; AValue: Single;
      const ALabel: string; AMin, AMax: Double; AShowValue: Boolean = True);
    procedure Progress(X, Y, W, H: Integer; APct: Integer; AColor: TMediaColor);
    procedure DrawPillLabel(const S: string; X, Y, W: Integer; C: TMediaColor;
      Bold: Boolean = False; Align: TMediaTextAlign = maLeft);
    procedure LogBox(X, Y, W, H: Integer; AList: TStringList; const AEmpty: string);
    procedure InspectorFrame;
    procedure KV(const AKey, AValue: string; Y: Integer; AW: Integer;
      AValueColor: TMediaColor; AVar: Boolean = False);
    { pages }
    procedure PaintTopBar;
    procedure PaintNav;
    procedure PaintInspector;
    procedure PaintTaskBar;
    procedure PaintStatusBar;
    procedure PaintOverview;
    procedure PaintPlayer;
    procedure PaintConvert;
    procedure PaintConvertVideo(X, Y, W, H: Integer);
    procedure PaintConvertAudio(X, Y, W, H: Integer);
    procedure PaintConvertMux(X, Y, W, H: Integer);
    procedure PaintStream;
    procedure PaintStreamPush(X, Y, W, H: Integer);
    procedure PaintStreamPull(X, Y, W, H: Integer);
    procedure PaintStreamServer(X, Y, W, H: Integer);
    procedure PaintProcess;
    procedure PaintMcp;
    procedure PaintAbout;
    procedure PaintInspectorOverview(X, Y, W, H: Integer);
    procedure PaintInspectorPlayer(X, Y, W, H: Integer);
    procedure PaintInspectorConvert(X, Y, W, H: Integer);
    procedure PaintInspectorStream(X, Y, W, H: Integer);
    procedure PaintInspectorProcess(X, Y, W, H: Integer);
    procedure PaintInspectorMcp(X, Y, W, H: Integer);
    procedure PaintInspectorAbout(X, Y, W, H: Integer);
    procedure ApplyFfmpegMode(const AMode: string);
    { actions }
    procedure DoClick(const AId: string);
    procedure BrowseField(const AField: string; ASave: Boolean; const AFilter: string);
    procedure DeriveOutputIfEmpty(const AInField, AOutField, ASuffix, AExt: string);
    procedure GenDemoAndOpen(const AKind: string);
    procedure OpenMedia(const AFileName: string; APlay: Boolean = False);
    procedure StartVideoTranscode;
    procedure AddAudioQueue;
    procedure StartAudioBatch;
    procedure StartNextAudio;
    procedure CancelTask;
    procedure RunMux;
    procedure RunDemux;
    procedure StartPush;
    procedure StartPull;
    procedure ToggleStreamServer;
    procedure ToggleMcp;
    procedure PollMcpLogs;
    procedure ApplyQueueResult(AIdx: Integer; const AOutcome: TStudioOutcome);
    procedure SetQueueStatus(AIdx: Integer; ASt: TQueueStatus; const ASummary: string);
    procedure UpdateSliderValue(const AId: string; AX: Integer);
    function QueueCounts(out AWait, ARun, ADone, AFail: Integer): string;
    function MpcEndpoint: string;
  public
    constructor Create(AHost: TControl; AEdit: TEdit; AOpen: TOpenDialog;
      ASave: TSaveDialog);
    destructor Destroy; override;
    procedure Paint(AWidth, AHeight: Integer; ADC: HDC);
    procedure MouseDown(AX, AY: Integer; AButton: TMouseButton);
    procedure MouseMove(AX, AY: Integer; AShift: TShiftState);
    procedure MouseUp(AX, AY: Integer);
    procedure EditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure EditExit;
    procedure Tick;
    procedure HandleCloseQuery(var CanClose: Boolean);
    procedure SaveScreenshot(const AFileName: string);
    procedure SetStartupScreen(APage: Integer; ADark: Boolean; ATab: Integer);
    procedure PrepareDemo(const AKind: string);
    function WorkIdle: Boolean;
    function UiSmokeReport: string;
    property Page: TShellPage read FPage;
  end;

const
  cToolNames: array[0..12] of string = (
    'mediakit_ping', 'mediakit_probe', 'mediakit_format_center',
    'mediakit_mux_raw', 'mediakit_demux', 'mediakit_transcode_audio',
    'mediakit_generate_demo', 'mediakit_transcode_video', 'mediakit_play_open',
    'mediakit_play_control', 'mediakit_stream_push', 'mediakit_stream_pull',
    'mediakit_stream_server');
  cToolDescs: array[0..12] of string = (
    '服务探活 / 引擎版本', '媒体容器与轨道探测', '11 个格式能力档案',
    '裸流封装 MP4/MKV/FLAC', '容器解封装裸流', '音频转码 MP3/AAC/FLAC/Opus',
    '内置合成器生成演示样片', '原生 H.264/H.265 视频转码', '打开共享播放器',
    '播放/暂停/停止/跳转/音量', 'RTMP/RTSP 推流', '拉流录制 MP4/MKV',
    '内置 RTMP/RTSP 中继服务');

function HexToInt(const S: string; ADef: Integer = 0): Integer;

implementation

uses MediaKitStudio.ProcessBus;

function HexToInt(const S: string; ADef: Integer): Integer;
begin
  Result := StrToIntDef(S, ADef);
end;

function TickNow: QWord; inline;
begin
  Result := GetTickCount64;
end;

function SecText(A: Double): string;
var s: Integer;
begin
  if A < 0 then A := 0;
  s := Trunc(A);
  Result := Format('%.2d:%.2d', [s div 60, s mod 60]);
end;

function IfV(ACond: Boolean; const ATrue, AFalse: string): string; overload;
begin
  if ACond then Result := ATrue else Result := AFalse;
end;

function IfV(ACond: Boolean; const ATrue, AFalse: TMediaColor): TMediaColor; overload;
begin
  if ACond then Result := ATrue else Result := AFalse;
end;

function IfV(ACond: Boolean; ATrue, AFalse: Integer): Integer; overload;
begin
  if ACond then Result := ATrue else Result := AFalse;
end;

function C(const R, G, B: Byte; A: Byte = 255): TMediaColor; inline;
begin
  Result := MediaRGB(R, G, B, A);
end;

function TAlpha(Col: TMediaColor; A: Byte): TMediaColor; inline;
begin
  Result := MediaAlpha(Col, A);
end;

function TKeyColor(const S: string): TMediaColor;
begin
  Result := MediaRGB(StrToIntDef('$' + Copy(S, 1, 2), 255),
    StrToIntDef('$' + Copy(S, 3, 2), 255), StrToIntDef('$' + Copy(S, 5, 2), 255));
end;

function HexColor(const S: string): TMediaColor;
begin
  Result := MediaRGB(StrToIntDef('$' + Copy(S, 1, 2), 255),
    StrToIntDef('$' + Copy(S, 3, 2), 255), StrToIntDef('$' + Copy(S, 5, 2), 255));
end;

procedure TMediaShell.SetTheme(ADark: Boolean);
begin
  FTheme := StudioPalette(ADark);
  RefreshTheme;
end;

procedure TMediaShell.RefreshTheme;
begin
  if FEdit <> nil then
  begin
    FEdit.Color := FTheme.Inset;
    FEdit.Font.Color := FTheme.Text;
    FEdit.Font.Name := 'Microsoft YaHei UI';
    FEdit.Font.Height := -16;
  end;
end;

function TMediaShell.IsDark: Boolean;
begin
  Result := FTheme.Dark;
end;

function TMediaShell.FVal(const AId, ADef: string): string;
var
  p: Integer;
  v: string;
begin
  v := FFields.Values[AId];
  if v = '' then
    Exit(ADef);
  p := Pos('=', v);
  if p = 0 then
    Exit(v);
  Result := v;
end;

function Copy2Name(const S: string): string;
var p: Integer;
begin p := Pos('=', S); if p > 0 then Result := Copy(S, 1, p - 1) else Result := S; end;

procedure TMediaShell.SetF(const AId, AValue: string);
var
  idx, i: Integer;
begin
  idx := -1;
  for i := 0 to FFields.Count - 1 do
  begin
    if Copy2Name(FFields[i]) = AId then
    begin
      idx := i;
      Break;
    end;
  end;
  if idx >= 0 then
    FFields[idx] := AId + '=' + AValue
  else
    FFields.Add(AId + '=' + AValue);
end;

function TMediaShell.FInt(const AId: string; ADef: Integer): Integer;
begin
  Result := StrToIntDef(FVal(AId, IntToStr(ADef)), ADef);
end;

function TMediaShell.FBool(const AId: string; ADef: Boolean): Boolean;
var s: string;
begin
  s := FVal(AId, BoolToStr(ADef, '1', '0'));
  Result := (s = '1') or SameText(s, 'true');
end;

procedure TMediaShell.AddLog(AList: TStringList; const ALine: string; AMax: Integer);
begin
  if AList = nil then Exit;
  AList.Add(Format('[%s] %s', [FormatDateTime('hh:nn:ss', Now), ALine]));
  while AList.Count > AMax do
    AList.Delete(0);
end;

procedure TMediaShell.AddLogRaw(AList: TStringList; const ALine: string; AMax: Integer);
begin
  if AList = nil then Exit;
  AList.Add(ALine);
  while AList.Count > AMax do
    AList.Delete(0);
end;

procedure TMediaShell.LogEvent(const ALine: string);
begin
  AddLog(FLogs, ALine);
end;

procedure TMediaShell.Toast(const AMsg: string);
begin
  FToast := AMsg;
  FToastUntil := TickNow + 3600;
  Invalidate;
end;

procedure TMediaShell.Invalidate;
begin
  if FHost <> nil then
    FHost.Invalidate;
end;

procedure TMediaShell.Hit(const AId: string; AX, AY, AW, AH: Integer);
var n: Integer;
begin
  if (AW <= 0) or (AH <= 0) then Exit;
  n := Length(FHits);
  SetLength(FHits, n + 1);
  FHits[n].Id := AId;
  FHits[n].X := AX; FHits[n].Y := AY;
  FHits[n].W := AW; FHits[n].H := AH;
  SetRect(AId, AX, AY, AW, AH);
end;

function TMediaShell.FindHit(AX, AY: Integer): string;
var i: Integer;
begin
  Result := '';
  for i := High(FHits) downto 0 do
    if (AX >= FHits[i].X) and (AX < FHits[i].X + FHits[i].W) and
       (AY >= FHits[i].Y) and (AY < FHits[i].Y + FHits[i].H) then
      Exit(FHits[i].Id);
end;

procedure TMediaShell.SetRect(const AId: string; AX, AY, AW, AH: Integer);
begin
  if FRects = nil then Exit;
  FRects.Values[AId] := Format('%d,%d,%d,%d', [AX, AY, AW, AH]);
end;

function TMediaShell.GetRect(const AId: string; out R: TRect): Boolean;
var s: string; p: TStringList;
begin
  Result := False;
  R := Classes.Rect(0, 0, 0, 0);
  s := FRects.Values[AId];
  if s = '' then Exit;
  p := TStringList.Create;
  try
    p.Delimiter := ',';
    p.StrictDelimiter := True;
    p.DelimitedText := s;
    if p.Count >= 4 then
    begin
      R.Left := StrToIntDef(p[0], 0); R.Top := StrToIntDef(p[1], 0);
      R.Right := R.Left + StrToIntDef(p[2], 0);
      R.Bottom := R.Top + StrToIntDef(p[3], 0);
      Result := True;
    end;
  finally
    p.Free;
  end;
end;

constructor TMediaShell.Create(AHost: TControl; AEdit: TEdit; AOpen: TOpenDialog;
  ASave: TSaveDialog);
begin
  inherited Create;
  FHost := AHost; FEdit := AEdit; FDlgOpen := AOpen; FDlgSave := ASave;

  FSurface := TMediaSurface.Create;

  FFields := TStringList.Create;
  FLogs := TStringList.Create;
  FMuxLogs := TStringList.Create;
  FMcpLogs := TStringList.Create;
  FStreamLog := TStringList.Create;
  FRects := TStringList.Create;
  FRects.NameValueSeparator := '=';
  FFields.NameValueSeparator := '=';
  FFields.CaseSensitive := False;
  FFields.UseLocale := False;
  FRects.UseLocale := False;
  FPage := spOverview;
  FConvTab := 0; FStreamTab := 0;
  FShotDemo := ''; FShotDemoAt := 0; FShotHold := 0;
  FLastOK := False; FLastResultKind := ''; FLastSummary := '尚无任务结果';
  FTaskQueueIdx := -1;
  FTaskStartedAt := 0;
  FToastUntil := 0;
  FLastLogPoll := 0;

  Randomize;

  SetF('vfmt', 'mp4');

  SetF('vvc', 'h264');
  SetF('vac', 'aac');
  SetF('vq', '24');
  SetF('vbr', '128');
  SetF('acodec', 'mp3');
  SetF('arate', '44100');
  SetF('ach', '2');
  SetF('abr', '192');

  SetF('muxfmt', 'mp4');
   SetF('muxfps', '30'); SetF('muxac', 'auto');
  SetF('pushproto', 'rtmp'); SetF('pushrt', '1');
  SetF('pullproto', 'rtmp'); SetF('pulldur', '8'); SetF('pullauto', '1');
  SetF('srvproto', 'rtmp'); SetF('srvhost', '127.0.0.1'); SetF('srvport', '1935');
  SetF('mcp_host', '127.0.0.1'); SetF('mcp_port', '19931');
  SetF('mcp_token', 'zms-local-' + LowerCase(IntToHex(Random(MaxInt), 8)));

  SetF('ffmpegmode', StudioFfmpegModeNorm);

  StudioFfmpegMode := FVal('ffmpegmode', 'auto');

  SetTheme(True);

  if FEdit <> nil then
  begin
    FEdit.Visible := False;
    FEdit.BorderStyle := bsNone;
    FEdit.AutoSize := False;
    FEdit.Color := FTheme.Inset;
    FEdit.Font.Color := FTheme.Text;
  end;

  Toast('欢迎使用 Z-MediaStudio 3.0 · ZIPC 多进程媒体工作台');

end;

destructor TMediaShell.Destroy;
var i: Integer;
begin
  if FTask <> nil then
  begin
    FTask.RequestCancel;
    for i := 1 to 30 do
      if FTask.Finished then Break else Sleep(50);
    if FTask.Finished then FTask.Free;
    FTask := nil;
  end;
  if FMCPHttp <> nil then begin FMCPHttp.Stop; FMCPHttp.Free; end;
  if FMCPCore <> nil then FMCPCore.Free;
  try
    if SharedStreamServer.Active then
      SharedStreamServer.Stop;
  except
  end;
  try
    SharedPlayback.Stop;
    SharedPlayback.Close;
  except
  end;
  FSurface.Free;
  FFields.Free; FLogs.Free; FMuxLogs.Free; FMcpLogs.Free; FStreamLog.Free;
  FRects.Free;
  inherited Destroy;
end;

procedure TMediaShell.HandleCloseQuery(var CanClose: Boolean);
begin
  CanClose := True;
end;

{ -------------------------------------------------------------------------- }
{ Drawing primitives                                                         }
{ -------------------------------------------------------------------------- }

procedure TMediaShell.Rect(X, Y, W, H: Integer; C: TMediaColor);
begin
  FSurface.FillRect(X, Y, W, H, C);
end;

procedure TMediaShell.Card(X, Y, W, H: Integer; AColor: TMediaColor; ARadius: Single);
begin
  FSurface.FillRoundRect(X, Y, W, H, ARadius, AColor);
  FSurface.StrokeRoundRect(X, Y, W, H, ARadius, FTheme.Border, 1);
end;

procedure TMediaShell.Txt(const S: string; X, Y, W: Integer; SizePx: Single;
  C: TMediaColor; Bold: Boolean; Align: TMediaTextAlign; Ellipsis: Boolean);
begin
  FSurface.Text(S, X, Y, W, SizePx, C, Bold, Align, Ellipsis);
end;

procedure TMediaShell.DrawPillLabel(const S: string; X, Y, W: Integer;
  C: TMediaColor; Bold: Boolean; Align: TMediaTextAlign);
begin
  FSurface.Text(S, X, Y, W, 13, C, Bold, Align, True);
end;

procedure TMediaShell.Field(AId: string; X, Y, W: Integer; const ALabel, APlaceholder: string;
  AReadOnly: Boolean; ASecret: Boolean);
var
  val, disp: string;
  r: TRect;
begin
  Txt(ALabel, X, Y, W, 11.5, FTheme.Text2);
  r.Left := X; r.Top := Y + 18; r.Right := X + W; r.Bottom := Y + 52;
  FSurface.FillRoundRect(r.Left, r.Top, W, 34, 8, FTheme.Inset);
  if FActiveEdit = AId then
    FSurface.StrokeRoundRect(r.Left, r.Top, W, 34, 8, FTheme.Accent, 1.5)
  else
    FSurface.StrokeRoundRect(r.Left, r.Top, W, 34, 8, FTheme.Border, 1);
  val := FVal(AId, '');
  if ASecret then disp := Copy(val, 1, 12) + '••••' else disp := val;
  if FActiveEdit = AId then
    Txt('', X + 10, Y + 26, W - 20, 13, FTheme.Text)
  else if disp = '' then
    Txt(APlaceholder, X + 10, Y + 26, W - 20, 12.5, FTheme.Muted, False, maLeft, True)
  else
    Txt(disp, X + 10, Y + 26, W - 20, 13, FTheme.Text, False, maLeft, True);
  if not AReadOnly then
    Hit('ed_' + AId, r.Left, r.Top, W, 34)
  else
    Hit('ro_' + AId, r.Left, r.Top, W, 34);
end;

procedure TMediaShell.Button(const AId, ALabel: string; X, Y, W, H: Integer;
  AKind: Integer; AEnabled: Boolean);
var
  bg, tx: TMediaColor;
  hot: Boolean;
begin
  hot := SameText(FActiveEdit, '') and (FDragId = '') and (FindHit(X + W div 2, Y + H div 2) = '');
  if not AEnabled then
  begin
    bg := FTheme.Surface2; tx := FTheme.Muted;
  end
  else if AKind = 1 then
  begin
    bg := FTheme.Accent; tx := MediaRGB(255, 255, 255);
  end
  else if AKind = 2 then
  begin
    bg := TAlpha(FTheme.Danger, 38); tx := FTheme.Danger;
  end
  else
  begin
    bg := FTheme.Surface2; tx := FTheme.Text;
  end;
  if AKind = 1 then
  begin
    FSurface.FillRoundRect(X, Y, W, H, 8, bg);
    if AEnabled then
      FSurface.StrokeRoundRect(X, Y, W, H, 8, TAlpha(FTheme.Accent2, 200), 1);
  end
  else
  begin
    FSurface.FillRoundRect(X, Y, W, H, 8, bg);
    FSurface.StrokeRoundRect(X, Y, W, H, 8,
      TAlpha(FTheme.Border, 220), 1);
  end;
  Txt(ALabel, X, Y + (H - 18) div 2 - 1, W, 13, tx, True, maCenter, True);
  if AEnabled then Hit(AId, X, Y, W, H);
end;

procedure TMediaShell.Pill(const AId, ALabel: string; X, Y, W: Integer; AActive: Boolean;
  AEnabled: Boolean);
var bg, tx: TMediaColor;
begin
  if AActive then
  begin
    bg := FTheme.Accent; tx := MediaRGB(255, 255, 255);
  end
  else
  begin
    bg := FTheme.Surface2; tx := IfV(AEnabled, FTheme.Text2, FTheme.Muted);
  end;
  FSurface.FillRoundRect(X, Y, W, 30, 8, bg);
  if not AActive then
    FSurface.StrokeRoundRect(X, Y, W, 30, 8, FTheme.Border, 1);
  Txt(ALabel, X, Y + 6, W, 12.5, tx, AActive, maCenter, True);
  if AEnabled then Hit(AId, X, Y, W, 30);
end;

procedure TMediaShell.Toggle(const AId: string; X, Y: Integer; AOn: Boolean;
  const ALabel: string);
begin
  Txt(ALabel, X, Y + 3, 160, 12.5, FTheme.Text2);
  FSurface.FillRoundRect(X + 170, Y, 42, 22, 11,
    IfV(AOn, FTheme.Accent, FTheme.Surface2));
  FSurface.StrokeRoundRect(X + 170, Y, 42, 22, 11, FTheme.Border, 1);
  if AOn then
    FSurface.FillCircle(X + 170 + 31, Y + 11, 8, MediaRGB(255, 255, 255))
  else
    FSurface.FillCircle(X + 170 + 11, Y + 11, 8, FTheme.Text2);
  Hit(AId, X + 170, Y, 42, 22);
end;

procedure TMediaShell.Slider(const AId: string; X, Y, W: Integer; AValue: Single;
  const ALabel: string; AMin, AMax: Double; AShowValue: Boolean);
var
  tx: Integer;
  v: Single;
  valDisp: string;
begin
  v := Math.Max(0, Math.Min(1, AValue));
  Txt(ALabel, X, Y, W - 60, 11.5, FTheme.Text2);
  if AShowValue then
  begin
    if SameText(ALabel, '音量') then
      valDisp := Format('%d%%', [Round(v * 100)])
    else
      valDisp := Format('%.0f', [AMin + (AMax - AMin) * v]);
    Txt(valDisp, X + W - 64, Y, 64, 12, FTheme.Accent, True, maRight);
  end;
  FSurface.FillRoundRect(X, Y + 24, W, 5, 3, FTheme.Surface2);
  tx := X + Round(W * v);
  FSurface.FillRoundRect(X, Y + 24, Max(3, tx - X), 5, 3, FTheme.Accent);
  FSurface.FillCircle(tx, Y + 26.5, 7, MediaRGB(255, 255, 255));
  FSurface.StrokeCircle(tx, Y + 26.5, 7, FTheme.Accent, 2);
  Hit(AId, X - 4, Y + 14, W + 8, 26);
end;

procedure TMediaShell.Progress(X, Y, W, H: Integer; APct: Integer; AColor: TMediaColor);
begin
  FSurface.FillRoundRect(X, Y, W, H, H / 2, FTheme.Surface2);
  APct := Max(0, Min(100, APct));
  if APct > 0 then
    FSurface.FillRoundRect(X, Y, Max(H, Round(W * APct / 100)), H, H / 2, AColor);
end;


procedure TMediaShell.LogBox(X, Y, W, H: Integer; AList: TStringList; const AEmpty: string);
var
  i, shown, maxLines: Integer;
  line: string;
begin
  FSurface.FillRoundRect(X, Y, W, H, 10, FTheme.Inset);
  FSurface.StrokeRoundRect(X, Y, W, H, 10, FTheme.Border, 1);
  maxLines := Max(1, (H - 20) div 20);
  if (AList = nil) or (AList.Count = 0) then
  begin
    Txt(AEmpty, X + 14, Y + 12, W - 28, 12, FTheme.Muted, False, maLeft, True);
    Exit;
  end;
  shown := 0;
  for i := Max(0, AList.Count - maxLines) to AList.Count - 1 do
  begin
    line := AList[i];
    Txt(line, X + 14, Y + 10 + shown * 20, W - 28, 11.5,
      IfV((i = AList.Count - 1), FTheme.Text, FTheme.Text2), False, maLeft, True);
    Inc(shown);
  end;
end;

{ -------------------------------------------------------------------------- }
{ Global paint                                                               }
{ -------------------------------------------------------------------------- }

procedure TMediaShell.Paint(AWidth, AHeight: Integer; ADC: HDC);
begin
  if (AWidth <= 0) or (AHeight <= 0) then Exit;
  if (AWidth <> FWidth) or (AHeight <> FHeight) then
  begin
    FWidth := AWidth; FHeight := AHeight;
    FSurface.Resize(AWidth, AHeight);
  end;
  FHits := nil;
  FSurface.BeginFrame;
  FSurface.Clear(FTheme.Bg);
  { main content backdrop tint }
  PaintTopBar;
  PaintNav;
  PaintInspector;
  PaintTaskBar;
  PaintStatusBar;
  { page content covers area between nav and inspector }
  case FPage of
    spOverview: PaintOverview;
    spPlayer: PaintPlayer;
    spConvert: PaintConvert;
    spStream: PaintStream;
    spProcess: PaintProcess;
    spMcp: PaintMcp;
    spAbout: PaintAbout;
  end;
  FSurface.EndFrame(ADC, 0, 0);
end;

procedure TMediaShell.PaintTopBar;
var
  x, y, pageX, pageW: Integer;
  title, sub, ffLabel, ffState: string;
  mcpOn: Boolean;
  ffOk: Boolean;
  ffMode: string;
  ffCol: TMediaColor;
begin
  Rect(0, 0, FWidth, 64, FTheme.Bg2);
  Rect(0, 63, FWidth, 1, FTheme.BorderSoft);
  { brand mark: solid accent tile, no gradient }
  FSurface.FillRoundRect(18, 15, 34, 34, 9, FTheme.Accent);
  FSurface.FillRect(31, 24, 3, 16, MediaRGB(255, 255, 255));
  FSurface.FillRect(34, 27, 3, 10, MediaRGB(255, 255, 255));
  FSurface.FillRect(37, 30, 3, 4, MediaRGB(255, 255, 255));
  Txt('Z-MediaStudio', 62, 12, 180, 18, FTheme.Text, True);
  Txt('v3.0.0 · ZIPC 多进程媒体工作台', 62, 36, 230, 11, FTheme.Text2, False, maLeft, True);
  case FPage of
    spOverview: begin title := '总览'; sub := '子进程媒体任务、播放、流媒体与智能体入口'; end;
    spPlayer: begin title := '播放器'; sub := '原生播放本地视频与音频'; end;
    spConvert: begin title := '转换'; sub := '子进程转码、音频批量队列与裸流封装'; end;
    spStream: begin title := '流媒体'; sub := '推流、拉流录制与内置中继服务'; end;
    spProcess: begin title := '进程总线'; sub := 'ZIPC + LingoFuse RPC；zShell 调度子进程；FFmpeg 桥接策略'; end;
    spMcp: begin title := 'MCP · Agent'; sub := '让 Z-AgentHub 直接调用同一个媒体引擎'; end;
  else begin title := '关于'; sub := 'Z-MediaStudio 3.0 与 Z-MediaKit 开源体系'; end;
  end;
  pageX := 240;
  pageW := FWidth - pageX - 446;
  if pageW > 120 then
  begin
    Txt(title, pageX, 12, pageW, 17, FTheme.Text, True, maLeft, True);
    Txt(sub, pageX, 36, pageW, 11.5, FTheme.Text2, False, maLeft, True);
  end;
  { right chips }
  x := FWidth - 18;
  x := x - 74;
  FSurface.FillRoundRect(x, 16, 74, 32, 8, FTheme.Surface2);
  FSurface.StrokeRoundRect(x, 16, 74, 32, 8, FTheme.Border, 1);
  Txt(IfV(FTheme.Dark, '浅色', '深色'), x, 23, 74, 12, FTheme.Text, False, maCenter, False);
  Hit('theme', x, 16, 74, 32);
  mcpOn := (FMCPHttp <> nil) and FMCPHttp.Started;
  x := x - 10 - 122;
  FSurface.FillRoundRect(x, 16, 122, 32, 8, IfV(mcpOn, FTheme.SuccessSoft, FTheme.Surface2));
  FSurface.StrokeRoundRect(x, 16, 122, 32, 8, IfV(mcpOn, TAlpha(FTheme.Success, 120), FTheme.Border), 1);
  FSurface.FillCircle(x + 15, 32, 4, IfV(mcpOn, FTheme.Success, FTheme.Muted));
  Txt(IfV(mcpOn, 'MCP 运行中', 'MCP 未启动'), x + 26, 23, 94, 12,
    IfV(mcpOn, FTheme.Success, FTheme.Text2), mcpOn, maLeft, True);
  Hit('mcp_top', x, 16, 122, 32);
  { FFmpeg bridge policy chip }
  ffMode := StudioFfmpegModeNorm;
  ffOk := StudioFfmpegAvailable;
  if ffMode = 'off' then ffLabel := 'FFmpeg 关闭'
  else if ffMode = 'always' then ffLabel := 'FFmpeg 强制'
  else ffLabel := 'FFmpeg 自动';
  if ffMode = 'off' then
  begin
    ffCol := FTheme.Muted;
    ffState := '关闭';
  end
  else if ffOk then
  begin
    ffCol := FTheme.Success;
    ffState := '就绪';
  end
  else
  begin
    ffCol := FTheme.Warning;
    ffState := '未找到';
  end;
  x := x - 10 - 166;
  FSurface.FillRoundRect(x, 16, 166, 32, 8, FTheme.Surface2);
  FSurface.StrokeRoundRect(x, 16, 166, 32, 8,
    IfV((ffMode <> 'off') and ffOk, TAlpha(FTheme.Success, 110), FTheme.Border), 1);
  FSurface.FillCircle(x + 15, 32, 4, ffCol);
  Txt(ffLabel + ' · ' + ffState, x + 26, 23, 132, 12, FTheme.Text, False, maLeft, True);
  Hit('ffmpeg_mode', x, 16, 166, 32);
  y := 0;
end;

procedure TMediaShell.PaintNav;
const
  names: array[0..6] of string = ('总览', '播放器', '转换', '流媒体', '进程总线', 'MCP · Agent', '关于');
var
  i, ty, ny, y, badgeX: Integer;
  active: Boolean;
  C: TMediaColor;
begin
  y := 64;
  Rect(0, y, 212, FHeight - y - 30, FTheme.Bg2);
  Rect(211, y, 1, FHeight - y - 30, FTheme.BorderSoft);
  Txt('工作区', 20, y + 18, 160, 11, FTheme.Muted, True);
  ny := y + 42;
  for i := 0 to 6 do
  begin
    active := Ord(FPage) = i;
    ty := ny + i * 46;
    if active then
    begin
      { solid tinted surface + accent rail: no gradient }
      FSurface.FillRoundRect(12, ty, 188, 40, 8, FTheme.AccentSoft);
      FSurface.FillRoundRect(12, ty + 9, 3, 22, 2, FTheme.Accent);
    end;
    C := IfV(active, FTheme.Accent, FTheme.Text2);
    { line icons }
    if i = 0 then
    begin
      FSurface.FillRoundRect(30, ty + 11, 7, 7, 2, C);
      FSurface.FillRoundRect(41, ty + 11, 7, 7, 2, C);
      FSurface.FillRoundRect(30, ty + 22, 7, 7, 2, C);
      FSurface.FillRoundRect(41, ty + 22, 7, 7, 2, C);
    end
    else if i = 1 then
    begin
      FSurface.FillCircle(39, ty + 20, 9, TAlpha(C, 46));
      FSurface.FillRect(36, ty + 15, 3, 10, C);
      FSurface.FillRect(39, ty + 17, 3, 6, C);
      FSurface.FillRect(42, ty + 19, 2, 2, C);
    end
    else if i = 2 then
    begin
      FSurface.Line(30, ty + 20, 48, ty + 20, C, 2);
      FSurface.Line(44, ty + 15, 49, ty + 20, C, 2);
      FSurface.Line(44, ty + 25, 49, ty + 20, C, 2);
      FSurface.Line(33, ty + 14, 33, ty + 26, C, 2);
    end
    else if i = 3 then
    begin
      FSurface.Arc(39, ty + 20, 10, 200, 100, C, 2);
      FSurface.Arc(39, ty + 20, 5, 200, 100, C, 2);
      FSurface.FillCircle(39, ty + 20, 2.2, C);
    end
    else if i = 4 then
    begin
      { process bus: three linked nodes }
      FSurface.StrokeRoundRect(29, ty + 11, 10, 8, 2, C, 1.6);
      FSurface.StrokeRoundRect(41, ty + 22, 10, 8, 2, C, 1.6);
      FSurface.Line(39, ty + 17, 46, ty + 24, C, 1.5);
      FSurface.FillCircle(31, ty + 26, 2.4, C);
      FSurface.Line(35, ty + 26, 45, ty + 26, C, 1.4);
    end
    else if i = 5 then
    begin
      FSurface.FillCircle(37, ty + 17, 2.5, C);
      FSurface.FillCircle(44, ty + 20, 2.5, C);
      FSurface.FillCircle(36, ty + 24, 2.5, C);
      FSurface.Line(37, ty + 17, 44, ty + 20, C, 1.2);
      FSurface.Line(37, ty + 17, 36, ty + 24, C, 1.2);
      FSurface.Line(44, ty + 20, 36, ty + 24, C, 1.2);
    end
    else
    begin
      FSurface.StrokeCircle(39, ty + 20, 9, C, 1.8);
      FSurface.FillCircle(39, ty + 15, 1.8, C);
      FSurface.Line(39, ty + 19, 39, ty + 26, C, 2);
    end;
    Txt(names[i], 62, ty + 11, 118, 13.5, C, active, maLeft, True);
    badgeX := 182;
    if i = 3 then
    begin
      if SharedStreamServer.Active then
        FSurface.FillCircle(badgeX, ty + 20, 3.5, FTheme.Success);
    end
    else if i = 4 then
    begin
      if StudioBusLiveWorkers > 0 then
        FSurface.FillCircle(badgeX, ty + 20, 3.5, FTheme.Success);
    end
    else if i = 5 then
    begin
      if (FMCPHttp <> nil) and FMCPHttp.Started then
        FSurface.FillCircle(badgeX, ty + 20, 3.5, FTheme.Success);
    end;
    Hit('nav' + IntToStr(i), 12, ty, 188, 40);
  end;
  { engine card bottom }
  ty := FHeight - 30 - 102;
  FSurface.FillRoundRect(14, ty, 184, 88, 10, FTheme.Surface);
  FSurface.StrokeRoundRect(14, ty, 184, 88, 10, FTheme.Border, 1);
  FSurface.FillCircle(31, ty + 20, 4, FTheme.Success);
  Txt('Z-MediaKit v3', 42, ty + 12, 140, 13, FTheme.Text, True);
  Txt('ZIPC · LingoFuse · zShell', 26, ty + 36, 164, 11, FTheme.Text2, False, maLeft, True);
  Txt('子进程媒体任务 · 可选 FFmpeg 桥接', 26, ty + 56, 164, 10.5, FTheme.Muted, False, maLeft, True);
end;

procedure TMediaShell.PaintTaskBar;
var
  y, x, tw, pct: Integer;
  stage: string;
  running: Boolean;
begin
  y := FHeight - 30 - 72;
  Rect(212, y, FWidth - 212, 72, FTheme.Bg2);
  Rect(212, y, FWidth - 212, 1, FTheme.BorderSoft);
  running := FTask <> nil;
  if running then
  begin
    Txt('当前任务', 232, y + 11, 120, 11, FTheme.Muted, True);
    Txt(FTask.Params.Title, 232, y + 29, Max(180, FWidth - 212 - 312 - 40), 13,
      FTheme.Text, True, maLeft, True);
    pct := Max(0, Min(100, FTask.LastPercent));
    stage := FTask.LastStage;
    x := FWidth - 312 - 20 - 300;
    if x < 520 then x := 520;
    tw := FWidth - x - 100;
    if tw > 80 then
    begin
      Progress(x, y + 28, tw, 8, pct, FTheme.Accent);
      Txt(stage, x, y + 44, tw, 11, FTheme.Text2, False, maLeft, True);
    end;
    Button('task_cancel', '取消任务', FWidth - 82, y + 20, 72, 32, 2, True);
  end
  else
  begin
    FSurface.FillCircle(236, y + 36, 5, FTheme.Success);
    Txt('就绪 · 无运行中任务', 250, y + 24, 360, 13, FTheme.Text, True);
    Txt('后台任务完成后结果会保留在右侧检查器与对应页面日志中', 250, y + 45,
      FWidth - 250 - 320, 11, FTheme.Muted, False, maLeft, True);
    if FLastResultKind <> '' then
      Txt(IfV(FLastOK, '最近成功：', '最近失败：') + FLastSummary,
        FWidth - 620, y + 24, 590, 12,
        IfV(FLastOK, FTheme.Text2, FTheme.Danger), False, maRight, True);
  end;
end;

procedure TMediaShell.PaintStatusBar;
var
  y, rx: Integer;
  left: string;
  mcpTxt: string;
begin
  y := FHeight - 30;
  Rect(0, y, FWidth, 30, FTheme.Bg2);
  Rect(0, y, FWidth, 1, FTheme.BorderSoft);
  if (FToast <> '') and (TickNow < FToastUntil) then
    left := FToast
  else
    left := 'Z-MediaStudio 3.0 · ZIPC + LingoFuse + zShell 多进程 · 原生引擎 / 可选 FFmpeg 桥接';
  Txt(left, 16, y + 7, FWidth - 360, 11.5,
    IfV((FToast <> '') and (TickNow < FToastUntil), FTheme.Accent, FTheme.Muted),
    False, maLeft, True);
  if (FMCPHttp <> nil) and FMCPHttp.Started then
    mcpTxt := Format('MCP: 运行中 :%d', [FMCPHttp.Port])
  else
    mcpTxt := 'MCP: 未启动';
  rx := FWidth - 16;
  Txt(mcpTxt, rx - 170, y + 7, 170, 11.5,
    IfV((FMCPHttp <> nil) and FMCPHttp.Started, FTheme.Success, FTheme.Muted),
    False, maRight);
  Txt('Z-MediaKit 3.0 · 多进程 + MCP', rx - 360, y + 7, 185, 11.5, FTheme.Text2, False, maRight);
end;

{ -------------------------------------------------------------------------- }
{ Inspector                                                                  }
{ -------------------------------------------------------------------------- }

procedure TMediaShell.InspectorFrame;
begin
  Rect(FWidth - 312, 64, 312, FHeight - 64 - 102, FTheme.Bg2);
  Rect(FWidth - 312, 64, 1, FHeight - 64 - 102, FTheme.BorderSoft);
end;

procedure TMediaShell.KV(const AKey, AValue: string; Y: Integer; AW: Integer;
  AValueColor: TMediaColor; AVar: Boolean);
var
  kw, x: Integer;
begin
  kw := 88;
  x := FWidth - 312 + 18;
  Txt(AKey, x, Y, kw, 11.5, FTheme.Muted);
  Txt(AValue, x + kw, Y, AW - kw, 11.5, AValueColor, False, maLeft, True);
end;

procedure TMediaShell.PaintInspector;
var
  x, y, w, h: Integer;
begin
  InspectorFrame;
  x := FWidth - 312 + 18;
  y := 64 + 18;
  w := 312 - 36;
  h := FHeight - 64 - 102 - 36;
  Txt('检查器', x, y, w, 12, FTheme.Muted, True);
  Inc(y, 26);
  case FPage of
    spOverview: PaintInspectorOverview(x, y, w, h - 26);
    spPlayer: PaintInspectorPlayer(x, y, w, h - 26);
    spConvert: PaintInspectorConvert(x, y, w, h - 26);
    spStream: PaintInspectorStream(x, y, w, h - 26);
    spProcess: PaintInspectorProcess(x, y, w, h - 26);
    spMcp: PaintInspectorMcp(x, y, w, h - 26);
    spAbout: PaintInspectorAbout(x, y, w, h - 26);
  end;
end;

procedure TMediaShell.PaintInspectorOverview(X, Y, W, H: Integer);
var
  iy, qw, qr, qd, qf: Integer;
  mcpTxt: string;
  mcpOn: Boolean;
begin
  iy := Y;
  Txt('引擎信息', X, iy, W, 14, FTheme.Text, True); Inc(iy, 26);
  Card(X, iy, W, 116, FTheme.Surface, 10);
  Txt('Z-MediaKit', X + 14, iy + 12, W - 28, 14, FTheme.Text, True);
  Txt('纯 Pascal 原生媒体支持体系', X + 14, iy + 34, W - 28, 11.5, FTheme.Text2);
  Txt('容器 · 编解码 · 播放 · RTMP/RTSP', X + 14, iy + 54, W - 28, 11.5, FTheme.Text2, False, maLeft, True);
  Txt(StudioBuildInfo, X + 14, iy + 78, W - 28, 10.5, FTheme.Muted, False, maLeft, True);
  Inc(iy, 132);

  Txt('当前状态', X, iy, W, 14, FTheme.Text, True); Inc(iy, 24);
  Txt('MCP 服务', X, iy, 110, 11.5, FTheme.Muted);
  mcpOn := (FMCPHttp <> nil) and FMCPHttp.Started;
  if mcpOn then mcpTxt := '运行中 · :' + IntToStr(FMCPHttp.Port) else mcpTxt := '未启动';
  Txt(mcpTxt, X + 100, iy, W - 100, 11.5,
    IfV(mcpOn, FTheme.Success, FTheme.Text2));
  Inc(iy, 22);
  Txt('中继服务', X, iy, 110, 11.5, FTheme.Muted);
  Txt(IfV(SharedStreamServer.Active, '运行中 · :' + IntToStr(SharedStreamServer.Port), '未启动'),
    X + 100, iy, W - 100, 11.5,
    IfV(SharedStreamServer.Active, FTheme.Success, FTheme.Text2));
  Inc(iy, 22);
  Txt('播放器', X, iy, 110, 11.5, FTheme.Muted);
  Txt(IfV(FVal('player_file', '') <> '', ExtractFileName(FVal('player_file', '')), '未打开媒体'),
    X + 100, iy, W - 100, 11.5, FTheme.Text2, False, maLeft, True);
  Inc(iy, 24);
  QueueCounts(qw, qr, qd, qf);
  Txt('音频队列', X, iy, 110, 11.5, FTheme.Muted);
  Txt(Format('等待 %d · 完成 %d · 失败 %d', [qw + qr, qd, qf]), X + 100, iy, W - 100, 11.5, FTheme.Text2);
  Inc(iy, 28);

  Txt('最近结果', X, iy, W, 14, FTheme.Text, True); Inc(iy, 24);
  Card(X, iy, W, 104, FTheme.Surface, 10);
  Txt(IfV(FLastOK, '成功', IfV(FLastResultKind = '', '尚无任务', '失败')),
    X + 14, iy + 12, W - 28, 11.5,
    IfV(FLastOK, FTheme.Success, IfV(FLastResultKind = '', FTheme.Muted, FTheme.Danger)), True);
  FSurface.Paragraph(FLastSummary, X + 14, iy + 32, W - 28, 11.5, FTheme.Text2, False, 1.4);
  Inc(iy, 120);

  Txt('快捷提示', X, iy, W, 14, FTheme.Text, True); Inc(iy, 24);
  FSurface.Paragraph('从总览页开始：打开媒体试听试看，或直接进入转换与流媒体；所有操作与 MCP 共享同一个引擎。',
    X, iy, W, 11.5, FTheme.Text2, False, 1.55);
end;

procedure TMediaShell.PaintInspectorPlayer(X, Y, W, H: Integer);
var
  st: TStudioPlaybackState;
  iy, i: Integer;
  path: string;
  stateTxt: string;
begin
  st := SharedPlayback.Snapshot;
  iy := Y;
  Txt('当前媒体', X, iy, W, 14, FTheme.Text, True); Inc(iy, 24);
  Card(X, iy, W, 84, FTheme.Surface, 10);
  path := st.FileName;
  if path = '' then path := '尚未打开文件';
  Txt(ExtractFileName(path), X + 12, iy + 12, W - 24, 12.5, FTheme.Text, True, maLeft, True);
  Txt(path, X + 12, iy + 34, W - 24, 10.5, FTheme.Muted, False, maLeft, True);
  Txt(IfV(st.Opened, st.InfoText, '支持 MP4 / MKV / FLAC'), X + 12, iy + 56, W - 24, 11,
    FTheme.Text2, False, maLeft, True);
  Inc(iy, 98);

  Txt('播放状态', X, iy, W, 14, FTheme.Text, True); Inc(iy, 24);
  case st.State of
    cpsClosed: stateTxt := '未打开';
    cpsReady: stateTxt := '已就绪';
    cpsPlaying: stateTxt := '播放中';
    cpsPaused: stateTxt := '已暂停';
    cpsEnded: stateTxt := '播放结束';
  else stateTxt := '未知';
  end;
  KV('状态', stateTxt, iy, W, IfV(st.State = cpsPlaying, FTheme.Success, FTheme.Text)); Inc(iy, 22);
  KV('位置', Format('%.2f 秒 / %.2f 秒', [st.PositionSeconds, st.DurationSeconds]), iy, W, FTheme.Text2); Inc(iy, 22);
  KV('解码帧', IntToStr(st.DecodedVideoFrames), iy, W, FTheme.Text2); Inc(iy, 22);
  KV('音量', Format('%d%%', [Round(st.Volume * 100)]), iy, W, FTheme.Text2); Inc(iy, 22);
  if st.LastError <> '' then
  begin
    KV('错误', st.LastError, iy, W, FTheme.Danger); Inc(iy, 22);
  end;
  Inc(iy, 8);

  Txt('轨道信息', X, iy, W, 14, FTheme.Text, True); Inc(iy, 22);
  if st.HasVideo then
  begin
    KV('视频', Format('%s · %dx%d', [st.VideoCodec, st.Width, st.Height]), iy, W, FTheme.Text2); Inc(iy, 22);
  end;
  if st.HasAudio then
  begin
    KV('音频', Format('%s · %d Hz · %d 声道', [st.AudioCodec, st.AudioSampleRate, st.AudioChannels]), iy, W, FTheme.Text2); Inc(iy, 22);
    KV('音频帧', IntToStr(st.AudioFrameCount), iy, W, FTheme.Text2); Inc(iy, 22);
  end;
  if (not st.HasVideo) and (not st.HasAudio) then
  begin
    Txt('打开文件后显示轨道参数', X, iy, W, 11.5, FTheme.Muted, False, maLeft, True);
    Inc(iy, 22);
  end;
  Inc(iy, 8);

  Txt('快捷键与提示', X, iy, W, 14, FTheme.Text, True); Inc(iy, 22);
  for i := 0 to 2 do
  begin
    case i of
      0: Txt('• 点击进度条可跳转播放位置', X, iy, W, 11.5, FTheme.Text2, False, maLeft, True);
      1: Txt('• 拖动音量滑杆调整输出音量', X, iy, W, 11.5, FTheme.Text2, False, maLeft, True);
      2: Txt('• 音视频均由内置解码器原生处理', X, iy, W, 11.5, FTheme.Text2, False, maLeft, True);
    end;
    Inc(iy, 22);
  end;
end;

procedure TMediaShell.PaintInspectorConvert(X, Y, W, H: Integer);
var
  iy, qw, qr, qd, qf: Integer;
begin
  iy := Y;
  Txt('当前模式', X, iy, W, 14, FTheme.Text, True); Inc(iy, 24);
  Card(X, iy, W, 64, FTheme.Surface, 10);
  case FConvTab of
    0: begin
      Txt('视频转码', X + 12, iy + 10, W - 24, 12.5, FTheme.Text, True);
      Txt('H.264/H.265 原生重编码，可换容器与音轨', X + 12, iy + 32, W - 24, 11, FTheme.Text2, False, maLeft, True);
    end;
    1: begin
      Txt('音频转码 · 批量队列', X + 12, iy + 10, W - 24, 12.5, FTheme.Text, True);
      Txt('MP3 / AAC / FLAC / Opus，队列顺序执行', X + 12, iy + 32, W - 24, 11, FTheme.Text2, False, maLeft, True);
    end;
  else
    begin
      Txt('封装解封装', X + 12, iy + 10, W - 24, 12.5, FTheme.Text, True);
      Txt('裸流 ↔ 容器，支持 MP4 / MKV / FLAC', X + 12, iy + 32, W - 24, 11, FTheme.Text2, False, maLeft, True);
    end;
  end;
  Inc(iy, 80);

  if FConvTab = 1 then
  begin
    Txt('队列统计', X, iy, W, 14, FTheme.Text, True); Inc(iy, 24);
    QueueCounts(qw, qr, qd, qf);
    KV('总计', IntToStr(Length(FQueue)), iy, W, FTheme.Text); Inc(iy, 22);
    KV('等待 / 运行', Format('%d / %d', [qw, qr]), iy, W, FTheme.Text2); Inc(iy, 22);
    KV('完成', IntToStr(qd), iy, W, FTheme.Success); Inc(iy, 22);
    KV('失败 / 取消', IntToStr(qf), iy, W, IfV(qf > 0, FTheme.Danger, FTheme.Text2)); Inc(iy, 22);
    Inc(iy, 10);
  end;

  Txt('最近一次结果', X, iy, W, 14, FTheme.Text, True); Inc(iy, 24);
  Card(X, iy, W, 138, FTheme.Surface, 10);
  Txt(IfV(FLastOK, '完成', IfV(FLastResultKind = '', '暂无结果', '未完成')),
    X + 12, iy + 12, W - 24, 11.5,
    IfV(FLastOK, FTheme.Success, IfV(FLastResultKind = '', FTheme.Muted, FTheme.Danger)), True);
  FSurface.Paragraph(FLastSummary, X + 12, iy + 32, W - 24, 11.5, FTheme.Text2, False, 1.45);
  if FLastOutput <> '' then
    Txt(ExtractFileName(FLastOutput) + ' · ' + IntToStr(FLastBytes) + ' B',
      X + 12, iy + 108, W - 24, 10.5, FTheme.Muted, False, maLeft, True);
  Inc(iy, 154);

  Txt('处理边界', X, iy, W, 14, FTheme.Text, True); Inc(iy, 22);
  FSurface.Paragraph('视频转码解码轨上限 600 秒，音频 1-2 声道；MP4 输出不接受 FLAC/Opus 音轨，请改用 MKV。',
    X, iy, W, 11.5, FTheme.Text2, False, 1.55);
end;

procedure TMediaShell.PaintInspectorStream(X, Y, W, H: Integer);
var
  iy, port: Integer;
  proto, url, taskTxt: string;
begin
  iy := Y;
  Txt('流媒体模式', X, iy, W, 14, FTheme.Text, True); Inc(iy, 24);
  Card(X, iy, W, 68, FTheme.Surface, 10);
  case FStreamTab of
    0: begin
      Txt('推流', X + 12, iy + 10, W - 24, 12.5, FTheme.Text, True);
      Txt('把本地媒体推送到 RTMP/RTSP 服务器', X + 12, iy + 32, W - 24, 11, FTheme.Text2, False, maLeft, True);
    end;
    1: begin
      Txt('拉流录制', X + 12, iy + 10, W - 24, 12.5, FTheme.Text, True);
      Txt('先录制为 MKV/MP4，再交给内置播放器预览', X + 12, iy + 32, W - 24, 11, FTheme.Text2, False, maLeft, True);
    end;
  else
    begin
      Txt('内置中继服务', X + 12, iy + 10, W - 24, 12.5, FTheme.Text, True);
      Txt('一个进程同时承担流媒体服务器与播放器', X + 12, iy + 32, W - 24, 11, FTheme.Text2, False, maLeft, True);
    end;
  end;
  Inc(iy, 84);

  Txt('本地环回示例', X, iy, W, 14, FTheme.Text, True); Inc(iy, 22);
  proto := FVal('srvproto', 'rtmp');
  if proto = 'rtsp' then port := 8554 else port := 1935;
  url := proto + '://127.0.0.1:' + IntToStr(FInt('srvport', port)) + '/live/demo';
  Card(X, iy, W, 62, FTheme.Inset, 8);
  Txt(url, X + 12, iy + 12, W - 24, 12, FTheme.Accent, True, maLeft, True);
  Txt('启动中继后，推流地址与拉流地址均可填它', X + 12, iy + 34, W - 24, 10.5, FTheme.Muted, False, maLeft, True);
  Inc(iy, 78);

  Txt('当前状态', X, iy, W, 14, FTheme.Text, True); Inc(iy, 22);
  KV('中继', IfV(SharedStreamServer.Active,
    StreamProtocolName(SharedStreamServer.Protocol) + ' :' + IntToStr(SharedStreamServer.Port),
    '未启动'), iy, W, IfV(SharedStreamServer.Active, FTheme.Success, FTheme.Text2)); Inc(iy, 22);
  if SharedStreamServer.Active then
  begin
    FSurface.Paragraph(SharedStreamServer.StatsText, X, iy, W, 11, FTheme.Text2, False, 1.5);
    Inc(iy, 46);
  end;
  if FTask <> nil then taskTxt := FTask.LastStage else taskTxt := '空闲';
  KV('任务', taskTxt, iy, W,
    IfV(FTask <> nil, FTheme.Warning, FTheme.Text2)); Inc(iy, 26);

  Txt('边界说明', X, iy, W, 14, FTheme.Text, True); Inc(iy, 22);
  FSurface.Paragraph('推拉流任务由 worker 子进程执行；拉流先写入容器再播放，不承诺超低延迟直播；RTSP 服务支持同源发布与转发。',
    X, iy, W, 11.5, FTheme.Text2, False, 1.55);
end;

procedure TMediaShell.PaintInspectorMcp(X, Y, W, H: Integer);
var
  iy, port: Integer;
  token: string;
begin
  iy := Y;
  Txt('Z-AgentHub 接入', X, iy, W, 14, FTheme.Text, True); Inc(iy, 22);
  FSurface.Paragraph('1. 在 MCP 页启动内置 HTTP 服务。' + #13#10 +
    '2. Z-AgentHub 注册 Streamable HTTP 服务器。' + #13#10 +
    '3. 请求头携带 Bearer Token，调用 13 个 mediakit_* 工具。',
    X, iy, W, 11.5, FTheme.Text2, False, 1.35);
  Inc(iy, 110);

  Txt('端点与鉴权', X, iy, W, 14, FTheme.Text, True); Inc(iy, 22);
  Card(X, iy, W, 148, FTheme.Inset, 8);
  port := FInt('mcp_port', 19931);
  Txt('HTTP Endpoint', X + 12, iy + 10, W - 24, 10.5, FTheme.Muted);
  Txt('http://' + FVal('mcp_host', '127.0.0.1') + ':' + IntToStr(port) + '/mcp',
    X + 12, iy + 28, W - 24, 11.5, FTheme.Accent, True, maLeft, True);
  Txt('Health Check', X + 12, iy + 58, W - 24, 10.5, FTheme.Muted);
  Txt('http://' + FVal('mcp_host', '127.0.0.1') + ':' + IntToStr(port) + '/health',
    X + 12, iy + 76, W - 24, 11.5, FTheme.Text2, False, maLeft, True);
  Txt('Payload 示例', X + 12, iy + 104, W - 24, 10.5, FTheme.Muted);
  Txt('{"mcpServers":{"zmediastudio":{"url":"...","headers":{"Authorization":"Bearer <token>"}}}}',
    X + 12, iy + 120, W - 24, 10, FTheme.Text2, False, maLeft, True);
  Inc(iy, 164);

  Txt('服务状态', X, iy, W, 14, FTheme.Text, True); Inc(iy, 22);
  KV('状态', IfV((FMCPHttp <> nil) and FMCPHttp.Started, '运行中', '未启动'), iy, W,
    IfV((FMCPHttp <> nil) and FMCPHttp.Started, FTheme.Success, FTheme.Text2)); Inc(iy, 22);
  KV('工具数', IntToStr(MCP_TOOL_COUNT), iy, W, FTheme.Text2); Inc(iy, 22);
  if FMCPCore <> nil then
  begin
    KV('请求 / 工具', Format('%d / %d', [FMCPCore.RequestCount, FMCPCore.ToolCallCount]), iy, W, FTheme.Text2); Inc(iy, 22);
    KV('工具错误', IntToStr(FMCPCore.ToolErrorCount), iy, W, FTheme.Text2); Inc(iy, 22);
  end;
  Inc(iy, 8);
  Txt('工具语义说明', X, iy, W, 14, FTheme.Text, True); Inc(iy, 22);
  FSurface.Paragraph('MCP 与桌面 UI、CLI 调用同一套 Core 操作和同一个播放器、同一个流媒体中继实例，状态互通。',
    X, iy, W, 11.5, FTheme.Text2, False, 1.55);
  token := FVal('mcp_token', '');
  if token <> '' then
    Txt('Token: ' + Copy(token, 1, 10) + '…', X, FHeight - 102 - 32, W, 10.5, FTheme.Muted, False, maLeft, True);
end;

procedure TMediaShell.PaintInspectorAbout(X, Y, W, H: Integer);
var
  iy: Integer;
begin
  iy := Y;
  Txt('产品信息', X, iy, W, 14, FTheme.Text, True); Inc(iy, 24);
  Card(X, iy, W, 118, FTheme.Surface, 10);
  Txt('Z-MediaStudio', X + 14, iy + 12, W - 28, 15, FTheme.Text, True);
  Txt('版本 3.0.0 · 多进程架构', X + 14, iy + 38, W - 28, 11.5, FTheme.Text2);
  Txt('引擎 Z-MediaKit', X + 14, iy + 58, W - 28, 11.5, FTheme.Text2);
  Txt('界面：LCL 宿主 + GDI+ 自绘渲染主壳', X + 14, iy + 78, W - 28, 11, FTheme.Text2, False, maLeft, True);
  Txt('许可证 GPL-3.0-or-later · 全开源', X + 14, iy + 96, W - 28, 11, FTheme.Muted);
  Inc(iy, 134);

  Txt('核心承诺', X, iy, W, 14, FTheme.Text, True); Inc(iy, 22);
  FSurface.Paragraph('• 媒体任务在独立子进程中执行（ZIPC + LingoFuse）' + #13#10 +
    '• 原生 Z-MediaKit 子进程 + 可选 FFmpeg 桥接' + #13#10 +
    '• 原生 MCP 让智能体直接复用桌面能力' + #13#10 +
    '• 安装程序离线交付，可独立运行',
    X, iy, W, 11.5, FTheme.Text2, False, 1.5);
  Inc(iy, 112);

  Txt('运行环境', X, iy, W, 14, FTheme.Text, True); Inc(iy, 22);
  KV('系统', 'Windows x64', iy, W, FTheme.Text2); Inc(iy, 22);
  KV('UI 画布', '1480 × 940 · 最小 1240 × 780', iy, W, FTheme.Text2, True); Inc(iy, 22);
  KV('格式', 'MP4 · MKV · FLAC', iy, W, FTheme.Text2); Inc(iy, 22);
  KV('协议', 'RTMP · RTSP', iy, W, FTheme.Text2); Inc(iy, 22);
end;

{ -------------------------------------------------------------------------- }
{ Page: Overview                                                             }
{ -------------------------------------------------------------------------- }

procedure TMediaShell.PaintOverview;
var
  cx, cy, cw, ch, y, gap, qw, i, r, cardW, cardH, tx: Integer;
  ffMode, ffLabel, ffPath: string;
  ffOk: Boolean;
begin
  cx := 232; cy := 80;
  cw := FWidth - 212 - 312 - 40;
  ch := FHeight - 64 - 102 - 32;
  if cw < 100 then Exit;

  Txt('总览', cx, cy, 200, 19, FTheme.Text, True);
  Txt('ZIPC 多进程媒体工作台 · 子进程转码 / 可选 FFmpeg 桥接 / 内置 MCP', cx, cy + 28, cw, 12, FTheme.Text2, False, maLeft, True);
  Inc(cy, 52);

  { Hero: solid surface with accent rail (no gradients) }
  cardH := 104;
  Card(cx, cy, cw, cardH, FTheme.Surface, 12);
  FSurface.FillRoundRect(cx, cy + 1, 4, cardH - 2, 2, FTheme.Accent);
  Txt('全能媒体工作台 · v3 多进程架构', cx + 22, cy + 14, 460, 19, FTheme.Text, True);
  Txt('视频/音频转码、本地播放、RTMP/RTSP 推拉流与中继全部保留；所有重活进入独立子进程，zShell 调度、ZIPC + LingoFuse RPC 通讯。',
    cx + 22, cy + 42, Max(260, cw - 270), 12, FTheme.Text2, False, maLeft, True);
  Txt('原生 Z-MediaKit 子进程 · 可选 FFmpeg 桥接（off / auto / always）· 内置 MCP 接入 Z-AgentHub',
    cx + 22, cy + 68, Max(260, cw - 270), 11.5, FTheme.Accent, True, maLeft, True);
  if cw > 620 then
  begin
    Txt('活动子进程', cx + cw - 212, cy + 14, 196, 10.5, FTheme.Muted, False, maRight);
    Txt(IntToStr(StudioBusLiveWorkers) + ' 活动 · ' + IntToStr(StudioBusSpawns) + ' 累计',
      cx + cw - 252, cy + 32, 236, 14, FTheme.Text, True, maRight);
    Txt('LingoFuse RPC ' + IntToStr(StudioBusRpcCalls) + ' 次', cx + cw - 212, cy + 58, 196, 11, FTheme.Text2, False, maRight);
  end;
  Inc(cy, cardH + 16);

  { Quick actions: 5 cards in one row }
  Txt('快捷操作', cx, cy, 200, 14, FTheme.Text, True);
  Inc(cy, 24);
  gap := 12;
  qw := (cw - gap * 4) div 5;
  cardH := 72;
  for i := 0 to 4 do
  begin
    r := cx + i * (qw + gap);
    Card(r, cy, qw, cardH, FTheme.Surface, 12);
    FSurface.FillRoundRect(r + 12, cy + 16, 4, 20, 2, FTheme.Accent);
    case i of
      0: begin Txt('媒体播放', r + 24, cy + 14, qw - 34, 13, FTheme.Text, True, maLeft, True); Txt('MP4 / MKV / FLAC', r + 24, cy + 38, qw - 34, 10.5, FTheme.Text2, False, maLeft, True); Hit('ov_play', r, cy, qw, cardH); end;
      1: begin Txt('视频转码', r + 24, cy + 14, qw - 34, 13, FTheme.Text, True, maLeft, True); Txt('子进程 · H.264/H.265', r + 24, cy + 38, qw - 34, 10.5, FTheme.Text2, False, maLeft, True); Hit('ov_video', r, cy, qw, cardH); end;
      2: begin Txt('音频批量', r + 24, cy + 14, qw - 34, 13, FTheme.Text, True, maLeft, True); Txt('MP3/AAC/FLAC/Opus', r + 24, cy + 38, qw - 34, 10.5, FTheme.Text2, False, maLeft, True); Hit('ov_audio', r, cy, qw, cardH); end;
      3: begin Txt('流媒体中心', r + 24, cy + 14, qw - 34, 13, FTheme.Text, True, maLeft, True); Txt('推流 · 拉流 · 中继', r + 24, cy + 38, qw - 34, 10.5, FTheme.Text2, False, maLeft, True); Hit('ov_stream', r, cy, qw, cardH); end;
      4: begin Txt('进程总线', r + 24, cy + 14, qw - 34, 13, FTheme.Text, True, maLeft, True); Txt('ZIPC · 子进程 · FFmpeg', r + 24, cy + 38, qw - 34, 10.5, FTheme.Text2, False, maLeft, True); Hit('ov_process', r, cy, qw, cardH); end;
    end;
  end;
  Inc(cy, cardH + 16);

  { v3 multiprocess engine row }
  Txt('v3 多进程引擎', cx, cy, 200, 14, FTheme.Text, True);
  Inc(cy, 24);
  gap := 12;
  cardW := (cw - gap * 2) div 3;
  cardH := 104;
  for i := 0 to 2 do
  begin
    r := cx + i * (cardW + gap);
    Card(r, cy, cardW, cardH, FTheme.Surface, 12);
    if i = 0 then
    begin
      Txt('zShell 子进程调度', r + 16, cy + 12, cardW - 32, 13.5, FTheme.Text, True);
      Txt('每个转码 / 推拉流任务派生独立 worker 进程，主进程只调度；任务结束回收子进程。',
        r + 16, cy + 38, cardW - 32, 11, FTheme.Text2, False, maLeft, True);
      Txt('Z.ShellRunner · --worker-bus --role=engine', r + 16, cy + cardH - 24, cardW - 32, 10.5, FTheme.Muted, False, maLeft, True);
    end
    else if i = 1 then
    begin
      Txt('LingoFuse over ZIPC', r + 16, cy + 12, cardW - 32, 13.5, FTheme.Text, True);
      Txt('子进程与宿主通过共享内存消息队列通讯：lingofuse.call 请求 / JSON 回复。',
        r + 16, cy + 38, cardW - 32, 11, FTheme.Text2, False, maLeft, True);
      Txt('ZIPC 队列 zms_<pid>_<n> · RPC 累计 ' + IntToStr(StudioBusRpcCalls) + ' 次', r + 16, cy + cardH - 24, cardW - 32, 10.5, FTheme.Muted, False, maLeft, True);
    end
    else
    begin
      ffMode := StudioFfmpegModeNorm;
      ffOk := StudioFfmpegAvailable;
      ffPath := StudioResolveFfmpegExe;
      if ffMode = 'off' then ffLabel := '关闭'
      else if ffMode = 'always' then ffLabel := '强制'
      else ffLabel := '自动';
      Txt('FFmpeg 桥接 · ' + ffLabel, r + 16, cy + 12, cardW - 32, 13.5, FTheme.Text, True);
      Txt('用户可选是否使用 FFmpeg：原生遇问题自动切换，或直接强制走 FFmpeg 子进程。',
        r + 16, cy + 38, cardW - 32, 11, FTheme.Text2, False, maLeft, True);
      if ffOk then
        tx := cardW - 32
      else
        tx := cardW - 32;
      Txt(IfV(ffOk, ExtractFileName(ffPath), '未找到 ffmpeg.exe'), r + 16, cy + cardH - 24, tx, 10.5,
        IfV(ffOk, FTheme.Success, FTheme.Warning), False, maLeft, True);
    end;
  end;
  Inc(cy, cardH + 16);

  { Capability grid 2x3 }
  Txt('能力矩阵', cx, cy, 200, 14, FTheme.Text, True);
  Inc(cy, 24);
  gap := 12;
  cardW := (cw - gap * 2) div 3;
  cardH := Max(72, (FHeight - 102 - 16 - cy - gap) div 2);
  for i := 0 to 5 do
  begin
    r := cx + (i mod 3) * (cardW + gap);
    y := cy + (i div 3) * (cardH + gap);
    Card(r, y, cardW, cardH, FTheme.Surface, 12);
    FSurface.FillRoundRect(r + 16, y + 16, 4, 16, 2, FTheme.Accent);
    case i of
      0: begin Txt('视频转码', r + 28, y + 12, cardW - 40, 13, FTheme.Text, True);
           Txt('原生 H.264/H.265 子进程解码重编码，MP4/MKV，可换音轨与画质；失败可回退 FFmpeg。', r + 16, y + 38, cardW - 32, 10.8, FTheme.Text2, False, maLeft, True); end;
      1: begin Txt('音频转码', r + 28, y + 12, cardW - 40, 13, FTheme.Text, True);
           Txt('MP3/AAC/FLAC/Opus 互转，采样率/声道/码率可调，支持批量队列与 FFmpeg 回退。', r + 16, y + 38, cardW - 32, 10.8, FTheme.Text2, False, maLeft, True); end;
      2: begin Txt('本地播放', r + 28, y + 12, cardW - 40, 13, FTheme.Text, True);
           Txt('内置播放器解码视频帧与音频，支持进度、音量、跳转与轨道检查器。', r + 16, y + 38, cardW - 32, 10.8, FTheme.Text2, False, maLeft, True); end;
      3: begin Txt('流媒体推拉', r + 28, y + 12, cardW - 40, 13, FTheme.Text, True);
           Txt('RTMP/RTSP 推流与拉流录制由 worker 子进程执行，拉流落盘再预览。', r + 16, y + 38, cardW - 32, 10.8, FTheme.Text2, False, maLeft, True); end;
      4: begin Txt('内置中继', r + 28, y + 12, cardW - 40, 13, FTheme.Text, True);
           Txt('RTMP/RTSP 中继服务，支持发布者转发与播放者拉流，可与推拉流联动。', r + 16, y + 38, cardW - 32, 10.8, FTheme.Text2, False, maLeft, True); end;
      5: begin Txt('原生 MCP', r + 28, y + 12, cardW - 40, 13, FTheme.Text, True);
           Txt('内置 13 个 mediakit_* 工具，HTTP + Bearer 鉴权，直接接入 Z-AgentHub。', r + 16, y + 38, cardW - 32, 10.8, FTheme.Text2, False, maLeft, True); end;
    end;
    if i = 5 then Hit('ov_mcp', r, y, cardW, cardH);
    if i = 4 then Hit('ov_stream', r, y, cardW, cardH);
  end;
end;

{ -------------------------------------------------------------------------- }
{ Page: Player                                                               }
{ -------------------------------------------------------------------------- }

procedure TMediaShell.PaintPlayer;
var
  cx, cy, cw, ch, y, sw, sh, ctlY, ctlH, bx, bw: Integer;
  st: TStudioPlaybackState;
  r: TMRaster;
  fw, fh, px, py, pw, ph: Integer;
  i: Integer;
  pos, dur: Double;
  tText: string;
begin
  cx := 232; cy := 80;
  cw := FWidth - 212 - 312 - 40;
  ch := FHeight - 64 - 102 - 32;
  if cw < 100 then Exit;

  Txt('播放器', cx, cy, 200, 19, FTheme.Text, True);
  Txt('打开本地 MP4 / MKV / FLAC，由内置 Z-MediaKit 播放器解码与播放', cx, cy + 28, cw, 12, FTheme.Text2);
  Inc(cy, 52);

  ctlH := 86;
  sw := cw;
  sh := FHeight - 102 - 16 - cy - ctlH - 10;
  if sh < 160 then sh := 160;
  { Stage }
  FSurface.FillRoundRect(cx, cy, sw, sh, 14, FTheme.Inset);
  FSurface.StrokeRoundRect(cx, cy, sw, sh, 14, FTheme.Border, 1);
  st := SharedPlayback.Snapshot;
  if not st.Opened then
  begin
    FSurface.FillCircle(cx + sw div 2, cy + sh div 2 - 34, 28, TAlpha(FTheme.Accent, 38));
    FSurface.FillCircle(cx + sw div 2, cy + sh div 2 - 34, 16, TAlpha(FTheme.Accent, 90));
    Txt('▶', cx + sw div 2 - 20, cy + sh div 2 - 48, 40, 24, FTheme.Accent, True, maCenter);
    Txt('打开一个媒体文件开始播放', cx + 20, cy + sh div 2 + 16, sw - 40, 15, FTheme.Text, True, maCenter);
    Txt('支持 MP4 / MKV / FLAC · H.264/H.265 视频 · AAC/MP3/FLAC/Opus 音频',
      cx + 20, cy + sh div 2 + 42, sw - 40, 11.5, FTheme.Text2, False, maCenter, True);
    Button('pl_open', '打开媒体', cx + sw div 2 - 150, cy + sh div 2 + 72, 140, 36, 1);
    Button('pl_demo', '生成演示样片', cx + sw div 2 + 10, cy + sh div 2 + 72, 140, 36, 0);
  end
  else if st.HasVideo then
  begin
    FLastFrameBits := nil; FLastFrameW := 0; FLastFrameH := 0;
    SharedPlayback.Lock;
    try
      r := SharedPlayback.CurrentFrame;
      if r <> nil then
      begin
        fw := r.Width; fh := r.Height;
        if (fw > 0) and (fh > 0) then
        begin
          { aspect-fit inside stage with padding }
          pw := sw - 24; ph := sh - 24;
          if Int64(fw) * ph > Int64(fh) * pw then
          begin
            pw := pw; ph := Round(pw * fh / fw);
          end
          else
          begin
            ph := ph; pw := Round(ph * fw / fh);
          end;
          px := cx + (sw - pw) div 2;
          py := cy + (sh - ph) div 2;
          FSurface.DrawFrame(px, py, pw, ph, r.Bits, fw, fh, 8);
          FLastFrameW := fw; FLastFrameH := fh;
        end;
      end;
    finally
      SharedPlayback.Unlock;
    end;
    { overlay filename }
    FSurface.FillRoundRect(cx + 14, cy + sh - 36, Min(sw - 28, 360), 26, 6, TAlpha(FTheme.Inset, 210));
    Txt(ExtractFileName(st.FileName), cx + 24, cy + sh - 32, Min(sw - 48, 340), 11.5, FTheme.Text, False, maLeft, True);
    { small controls overlay right }
    Button('pl_open', '打开', cx + sw - 210, cy + 10, 58, 28, 0);
    Button('pl_demo', '演示片', cx + sw - 146, cy + 10, 66, 28, 0);
  end
  else
  begin
    { Audio-only stage: animated waveform bars }
    FSurface.FillCircle(cx + sw div 2, cy + 48, 22, TAlpha(FTheme.Accent, 42));
    Txt('♫', cx + sw div 2 - 16, cy + 32, 32, 22, FTheme.Accent, True, maCenter);
    Txt(ExtractFileName(st.FileName), cx + 30, cy + 82, sw - 60, 15, FTheme.Text, True, maCenter, True);
    Txt(st.InfoText, cx + 30, cy + 106, sw - 60, 11.5, FTheme.Text2, False, maCenter, True);
    bx := cx + sw div 2 - 90;
    for i := 0 to 23 do
    begin
      bw := 4;
      ph := 8 + Round(28 * Abs(Sin((TickNow / 180.0) + i * 0.7)));
      if st.State <> cpsPlaying then ph := 10 + (i mod 5) * 4;
      FSurface.FillRoundRect(bx + i * 8, cy + sh - 70 - ph div 2, bw, ph, 2,
        TAlpha(IfV(st.State = cpsPlaying, FTheme.Accent, FTheme.Muted), 200));
    end;
    Button('pl_open', '打开媒体', cx + 16, cy + 12, 98, 30, 0);
    Button('pl_demo', '演示片', cx + 122, cy + 12, 74, 30, 0);
  end;

  { Control bar }
  ctlY := cy + sh + 10;
  Card(cx, ctlY, cw, ctlH, FTheme.Surface, 12);
  pos := st.PositionSeconds; dur := st.DurationSeconds;
  if dur > 0 then
    Slider('sld_pos', cx + 18, ctlY + 10, cw - 168, pos / dur, '', 0, dur, False)
  else
    Slider('sld_pos', cx + 18, ctlY + 10, cw - 168, 0, '', 0, 0, False);
  tText := Format('%s / %s', [SecText(pos), SecText(dur)]);
  Txt(tText, cx + cw - 136, ctlY + 20, 118, 12, FTheme.Text2, False, maRight);
  bx := cx + 18;
  Button('pl_open', '打开', bx, ctlY + 44, 58, 32, 0); Inc(bx, 64);
  Button('pl_demo', '演示片', bx, ctlY + 44, 68, 32, 0); Inc(bx, 74);
  if st.State = cpsPlaying then
    Button('pl_play', '暂停', bx, ctlY + 44, 68, 32, 1)
  else
    Button('pl_play', '播放', bx, ctlY + 44, 68, 32, 1, st.Opened);
  Inc(bx, 74);
  Button('pl_stop', '停止', bx, ctlY + 44, 62, 32, 0, st.Opened);
  Slider('sld_vol', cx + cw - 190, ctlY + 40, 172, st.Volume, '音量', 0, 1, True);
end;

{ -------------------------------------------------------------------------- }
{ Page: Convert                                                              }
{ -------------------------------------------------------------------------- }

procedure TMediaShell.PaintConvert;
var
  cx, cy, cw, bodyY, bodyH: Integer;
begin
  cx := 232; cy := 80;
  cw := FWidth - 212 - 312 - 40;
  if cw < 100 then Exit;
  Txt('转换', cx, cy, 200, 19, FTheme.Text, True);
  Txt('视频重编码、音频批量队列与裸流封装解封装', cx, cy + 28, cw, 12, FTheme.Text2);
  cy += 54;
  Pill('tab_conv_0', '视频转码', cx, cy, 98, FConvTab = 0);
  Pill('tab_conv_1', '音频转码 · 队列', cx + 108, cy, 132, FConvTab = 1);
  Pill('tab_conv_2', '封装解封装', cx + 250, cy, 112, FConvTab = 2);
  Inc(cy, 42);
  bodyY := cy;
  bodyH := FHeight - 102 - 16 - bodyY;
  case FConvTab of
    0: PaintConvertVideo(cx, bodyY, cw, bodyH);
    1: PaintConvertAudio(cx, bodyY, cw, bodyH);
  else
    PaintConvertMux(cx, bodyY, cw, bodyH);
  end;
end;

procedure TMediaShell.PaintConvertVideo(X, Y, W, H: Integer);
var
  cfgH, qy, rx, q, sliderW: Integer;
  fmt, vc, ac: string;
  i: Integer;
  brs: array[0..3] of Integer;
begin
  cfgH := Min(330, Max(310, H - 130));
  Card(X, Y, W, cfgH, FTheme.Surface, 14);
  Txt('视频转码', X + 18, Y + 14, 200, 14, FTheme.Text, True);
  Txt('原生 H.264/H.265 解码 + 重编码', X + 100, Y + 16, W - 118, 11, FTheme.Muted, False, maLeft, True);

  { input / output rows }
  Field('vin', X + 18, Y + 42, W - 18 - 18 - 72 - 12, '输入视频文件', '选择 MP4 / MKV 输入文件');
  Button('br_vin', '浏览', X + W - 18 - 72, Y + 60, 72, 34, 0);
  Field('vout', X + 18, Y + 98, W - 18 - 18 - 72 - 12, '输出文件（留空自动生成）', '例如 D:\\Media\\output.mp4');
  Button('br_vout', '另存为', X + W - 18 - 72, Y + 116, 72, 34, 0);

  { options row 1 }
  qy := Y + 158;
  Txt('输出容器', X + 18, qy, 80, 11.5, FTheme.Text2);
  fmt := FVal('vfmt', 'mp4');
  Pill('vfmt_mp4', 'MP4', X + 88, qy - 5, 66, fmt = 'mp4');
  Pill('vfmt_mkv', 'MKV', X + 162, qy - 5, 66, fmt = 'mkv');
  Txt('视频编码', X + 256, qy, 80, 11.5, FTheme.Text2);
  vc := FVal('vvc', 'h264');
  Pill('vvc_h264', 'H.264', X + 326, qy - 5, 72, vc = 'h264');
  Pill('vvc_h265', 'H.265', X + 406, qy - 5, 72, vc = 'h265');

  { options row 2 audio codec maybe wrap if narrow }
  qy := Y + 202;
  Txt('音频编码', X + 18, qy, 80, 11.5, FTheme.Text2);
  ac := FVal('vac', 'aac');
  rx := X + 88;
  Pill('vac_aac', 'AAC', rx, qy - 5, 56, ac = 'aac'); Inc(rx, 62);
  Pill('vac_mp3', 'MP3', rx, qy - 5, 56, ac = 'mp3'); Inc(rx, 62);
  Pill('vac_flac', 'FLAC', rx, qy - 5, 58, ac = 'flac'); Inc(rx, 64);
  Pill('vac_opus', 'Opus', rx, qy - 5, 58, ac = 'opus'); Inc(rx, 64);
  Pill('vac_none', '无音频', rx, qy - 5, 70, ac = 'none');

  { quality slider row }
  qy := Y + 236;
  q := Max(18, Min(36, FInt('vq', 24)));
  sliderW := Max(150, Min(280, W - 498));
  Slider('sld_vq', X + 18, qy, sliderW, (q - 18) / 18.0,
    '画质 QParam（18 清晰 / 36 更小）', 18, 36, True);
  rx := X + 18 + sliderW + 24;
  Txt('音频码率', rx, qy, 56, 11.5, FTheme.Text2);
  rx := rx + 60;
  brs[0] := 96; brs[1] := 128; brs[2] := 192; brs[3] := 256;
  for i := 0 to 3 do
  begin
    Pill('vbr_' + IntToStr(brs[i]), IntToStr(brs[i]), rx, qy - 5, 48, FInt('vbr', 128) = brs[i]);
    Inc(rx, 52);
  end;
  Button('v_start', IfV(FTask <> nil, '任务运行中', '开始视频转码'), X + W - 172, Y + cfgH - 46, 154, 34, 1, FTask = nil);

  { result/log card }
  qy := Y + cfgH + 14;
  Card(X, qy, W, Y + H - qy, FTheme.Surface, 14);
  Txt('处理结果与日志', X + 18, qy + 12, 220, 13, FTheme.Text, True);
  Txt(IfV(FLastOK, '最近成功', IfV(FLastResultKind = '', '等待任务', '最近失败')),
    X + W - 180, qy + 14, 162, 11.5,
    IfV(FLastOK, FTheme.Success, IfV(FLastResultKind = '', FTheme.Muted, FTheme.Danger)), True, maRight);
  FSurface.Paragraph(FLastSummary, X + 18, qy + 36, W - 36, 11.5,
    IfV(FLastResultKind = '', FTheme.Muted, FTheme.Text2), False, 1.4);
  if FLastDetail <> '' then
    FSurface.Paragraph(FLastDetail, X + 18, qy + 62, W - 36, 10.5, FTheme.Muted, False, 1.35);
  if FLastOutput <> '' then
    Txt('输出: ' + FLastOutput + ' · ' + IntToStr(FLastBytes) + ' 字节', X + 18, qy + 92, W - 36, 10.5, FTheme.Text2, False, maLeft, True);
  LogBox(X + 18, qy + 114, W - 36, Y + H - qy - 132, FLogs, '暂无任务日志。选择一个视频后点击“开始视频转码”。');
end;

procedure TMediaShell.PaintConvertAudio(X, Y, W, H: Integer);
var
  cfgH, qy, rx, i, qTop, qH, rowY: Integer;
  c, rt: string;
  brs: array[0..3] of Integer;
  rates: array[0..2] of Integer;
  st: TQueueStatus;
  stTxt: string;
  stCol: TMediaColor;
begin
  cfgH := 270;
  Card(X, Y, W, cfgH, FTheme.Surface, 14);
  Txt('音频转码', X + 18, Y + 14, 200, 14, FTheme.Text, True);
  Txt('可单次转码，也可把多个文件加入下面的批量队列顺序执行', X + 90, Y + 16, W - 108, 11, FTheme.Muted, False, maLeft, True);

  Field('ain', X + 18, Y + 40, W - 18 - 18 - 72 - 12, '输入音频 / 视频容器中的音轨', 'WAV / MP3 / AAC / FLAC / Opus / MP4 / MKV');
  Button('br_ain', '浏览', X + W - 18 - 72, Y + 58, 72, 34, 0);
  Field('aout', X + 18, Y + 96, W - 18 - 18 - 72 - 12, '输出文件（留空自动生成，加入队列后清空）', '留空将按编码自动生成 *_out 文件名');
  Button('br_aout', '另存为', X + W - 18 - 72, Y + 114, 72, 34, 0);

  { codec row }
  qy := Y + 156;
  Txt('编码', X + 18, qy, 40, 11.5, FTheme.Text2);
  c := FVal('acodec', 'mp3'); rx := X + 58;
  Pill('acodec_mp3', 'MP3', rx, qy - 5, 54, c = 'mp3'); Inc(rx, 58);
  Pill('acodec_aac', 'AAC', rx, qy - 5, 54, c = 'aac'); Inc(rx, 58);
  Pill('acodec_flac', 'FLAC', rx, qy - 5, 58, c = 'flac'); Inc(rx, 62);
  Pill('acodec_opus', 'Opus', rx, qy - 5, 58, c = 'opus'); Inc(rx, 69);

  Txt('采样率', rx, qy, 48, 11.5, FTheme.Text2); Inc(rx, 52);
  rates[0] := 0; rates[1] := 44100; rates[2] := 48000;
  for i := 0 to 2 do
  begin
    if rates[i] = 0 then rt := '保持' else rt := IntToStr(rates[i]);
    Pill('arate_' + IntToStr(rates[i]), rt, rx, qy - 5, IfV(rates[i] = 0, 54, 64), FInt('arate', 44100) = rates[i]);
    Inc(rx, IfV(rates[i] = 0, 58, 68));
  end;

  { channels & bitrate }
  qy := Y + 196;
  Txt('声道', X + 18, qy, 40, 11.5, FTheme.Text2);
  rx := X + 58;
  Pill('ach_0', '保持', rx, qy - 5, 54, FInt('ach', 2) = 0); Inc(rx, 58);
  Pill('ach_1', '单声道', rx, qy - 5, 68, FInt('ach', 2) = 1); Inc(rx, 72);
  Pill('ach_2', '立体声', rx, qy - 5, 68, FInt('ach', 2) = 2); Inc(rx, 82);
  Txt('码率', rx, qy, 36, 11.5, FTheme.Text2); Inc(rx, 40);
  brs[0] := 96; brs[1] := 128; brs[2] := 192; brs[3] := 320;
  for i := 0 to 3 do
  begin
    Pill('abr_' + IntToStr(brs[i]), IntToStr(brs[i]), rx, qy - 5, 50, FInt('abr', 192) = brs[i]);
    Inc(rx, 55);
  end;

  Button('a_add', '加入队列', X + 18, Y + cfgH - 50, 94, 34, 0);
  Button('a_start', '开始队列', X + 120, Y + cfgH - 50, 94, 34, 1, (FTask = nil) and (Length(FQueue) > 0));
  Button('a_cancel', '取消队列', X + 222, Y + cfgH - 50, 94, 34, 2, FTask <> nil);
  Button('a_clear', '清空队列', X + 324, Y + cfgH - 50, 94, 34, 0, (FTask = nil) and (Length(FQueue) > 0));

  { Queue card }
  qTop := Y + cfgH + 14;
  qH := Y + H - qTop;
  Card(X, qTop, W, qH, FTheme.Surface, 14);
  Txt('批量队列', X + 18, qTop + 12, 180, 13, FTheme.Text, True);
  Txt(Format('%d 项', [Length(FQueue)]), X + W - 120, qTop + 14, 102, 11.5, FTheme.Muted, False, maRight);
  { header }
  rowY := qTop + 40;
  Rect(X + 14, rowY, W - 28, 26, FTheme.Surface2);
  Txt('#', X + 22, rowY + 6, 28, 11, FTheme.Muted, True);
  Txt('输入文件', X + 52, rowY + 6, Max(80, W div 3), 11, FTheme.Muted, True);
  Txt('输出 / 编码', X + 52 + Max(80, W div 3) + 12, rowY + 6,
    Max(100, W div 3), 11, FTheme.Muted, True);
  Txt('状态', X + W - 168, rowY + 6, 70, 11, FTheme.Muted, True);
  Txt('摘要', X + W - 96, rowY + 6, 84, 11, FTheme.Muted, True);
  rowY += 30;
  for i := 0 to High(FQueue) do
  begin
    if rowY + 26 > qTop + qH - 8 then Break;
    if (i mod 2) = 1 then
      Rect(X + 14, rowY, W - 28, 26, TAlpha(FTheme.Surface2, 120));
    Txt(IntToStr(i + 1), X + 22, rowY + 6, 28, 11.5, FTheme.Muted);
    Txt(ExtractFileName(FQueue[i].InputFile), X + 52, rowY + 6, Max(80, W div 3) - 8, 11.5,
      FTheme.Text, False, maLeft, True);
    Txt(ExtractFileName(FQueue[i].OutputFile) + ' · ' + UpperCase(FQueue[i].Codec),
      X + 52 + Max(80, W div 3) + 12, rowY + 6, Max(100, W div 3), 11.5, FTheme.Text2, False, maLeft, True);
    st := FQueue[i].Status;
    case st of
      qsPending: begin stTxt := '等待'; stCol := FTheme.Text2; end;
      qsRunning: begin stTxt := '转码中'; stCol := FTheme.Warning; end;
      qsDone: begin stTxt := '完成'; stCol := FTheme.Success; end;
      qsFailed: begin stTxt := '失败'; stCol := FTheme.Danger; end;
    else begin stTxt := '取消'; stCol := FTheme.Muted; end;
    end;
    Txt(stTxt, X + W - 168, rowY + 6, 64, 11.5, stCol, True);
    Txt(FQueue[i].Summary, X + W - 96, rowY + 6, 84, 10.5, FTheme.Muted, False, maLeft, True);
    rowY += 26;
  end;
  if Length(FQueue) = 0 then
    Txt('队列为空：填写输入文件后点击“加入队列”，可多次添加再一键开始。',
      X + 18, rowY + 10, W - 36, 11.5, FTheme.Muted, False, maLeft, True);
end;

procedure TMediaShell.PaintConvertMux(X, Y, W, H: Integer);
var
  cw, rx, ry, qy: Integer;
  fmt, ac: string;
begin
  cw := (W - 14) div 2;
  Card(X, Y, cw, Min(380, H - 88), FTheme.Surface, 14);
  Txt('原始流封装', X + 16, Y + 12, cw - 32, 14, FTheme.Text, True);
  Txt('H.264/H.265 Annex-B + 裸音频 → MP4 / MKV', X + 16, Y + 34, cw - 32, 11, FTheme.Muted, False, maLeft, True);
  Field('mux_v', X + 16, Y + 58, cw - 32 - 66, '视频裸流（可空）', '.h264 / .h265');
  Button('br_mux_v', '浏览', X + cw - 16 - 58, Y + 76, 58, 34, 0);
  Field('mux_a', X + 16, Y + 110, cw - 32 - 66, '音频裸流（可空）', '.aac / .mp3 / .flac / .opus');
  Button('br_mux_a', '浏览', X + cw - 16 - 58, Y + 128, 58, 34, 0);
  Field('mux_out', X + 16, Y + 162, cw - 32 - 66, '输出容器文件', '例如 D:\\Media\\mux_out.mkv');
  Button('br_mux_out', '另存为', X + cw - 16 - 58, Y + 180, 58, 34, 0);
  qy := Y + 218;
  Txt('容器', X + 16, qy, 44, 11.5, FTheme.Text2);
  fmt := FVal('muxfmt', 'mp4');
  Pill('muxfmt_mp4', 'MP4', X + 62, qy - 5, 56, fmt = 'mp4');
  Pill('muxfmt_mkv', 'MKV', X + 124, qy - 5, 56, fmt = 'mkv');
  Txt('FPS', X + 196, qy, 34, 11.5, FTheme.Text2);
  Field('muxfps', X + 232, qy - 16, 60, '', '30');
  qy := Y + 262;
  Txt('音频编码', X + 16, qy, 64, 11.5, FTheme.Text2);
  ac := FVal('muxac', 'auto');
  rx := X + 82;
  Pill('muxac_auto', '自动', rx, qy - 5, 56, ac = 'auto'); Inc(rx, 60);
  Pill('muxac_aac', 'AAC', rx, qy - 5, 52, ac = 'aac'); Inc(rx, 56);
  Pill('muxac_mp3', 'MP3', rx, qy - 5, 52, ac = 'mp3'); Inc(rx, 56);
  Pill('muxac_flac', 'FLAC', rx, qy - 5, 56, ac = 'flac'); Inc(rx, 60);
  Pill('muxac_opus', 'Opus', rx, qy - 5, 56, ac = 'opus');
  Button('mux_run', '开始封装', X + cw - 126, Y + Min(380, H - 88) - 48, 110, 34, 1);

  rx := X + cw + 14;
  Card(rx, Y, cw, Min(380, H - 88), FTheme.Surface, 14);
  Txt('容器解封装', rx + 16, Y + 12, cw - 32, 14, FTheme.Text, True);
  Txt('MP4 / MKV / FLAC → 视频 Annex-B + 裸音频', rx + 16, Y + 34, cw - 32, 11, FTheme.Muted, False, maLeft, True);
  Field('demux_in', rx + 16, Y + 58, cw - 32 - 66, '输入容器文件', '例如 D:\\Media\\demo.mp4');
  Button('br_demux_in', '浏览', rx + cw - 16 - 58, Y + 76, 58, 34, 0);
  Field('demux_v', rx + 16, Y + 110, cw - 32 - 66, '视频裸流输出（可空）', '例如 D:\\Media\\out.h264');
  Button('br_demux_v', '另存为', rx + cw - 16 - 58, Y + 128, 58, 34, 0);
  Field('demux_a', rx + 16, Y + 162, cw - 32 - 66, '音频裸流输出（可空）', '例如 D:\\Media\\out.aac');
  Button('br_demux_a', '另存为', rx + cw - 16 - 58, Y + 180, 58, 34, 0);
  Txt('视频输出为 H.264/H.265 Annex-B；音频输出为裸流，AAC 自动补 ADTS 头。', rx + 16, Y + 222, cw - 32, 11, FTheme.Text2, False, maLeft, False);
  Button('demux_run', '开始解封装', rx + cw - 126, Y + Min(380, H - 88) - 48, 110, 34, 1);

  { log card below }
  ry := Y + Min(380, H - 88) + 14;
  if ry + 70 < Y + H then
  begin
    Card(X, ry, W, Y + H - ry, FTheme.Surface, 14);
    Txt('封装 / 解封装结果', X + 16, ry + 10, 220, 13, FTheme.Text, True);
    Txt(IfV(FLastOK, '成功', IfV(FLastResultKind = '', '暂无结果', '失败')),
      X + W - 140, ry + 12, 122, 11.5,
      IfV(FLastOK, FTheme.Success, IfV(FLastResultKind = '', FTheme.Muted, FTheme.Danger)), True, maRight);
    FSurface.Paragraph(FLastSummary, X + 16, ry + 32, W - 32, 11.5, FTheme.Text2, False, 1.4);
    if FLastDetail <> '' then
      FSurface.Paragraph(FLastDetail, X + 16, ry + 56, W - 32, 10.5, FTheme.Muted, False, 1.35);
    LogBox(X + 16, ry + 82, W - 32, Max(30, Y + H - ry - 98), FMuxLogs,
      '填写裸流或容器路径后开始处理，结果显示在这里。');
  end;
end;

{ -------------------------------------------------------------------------- }
{ Page: Stream                                                               }
{ -------------------------------------------------------------------------- }

procedure TMediaShell.PaintStream;
var
  cx, cy, cw, bodyH: Integer;
begin
  cx := 232; cy := 80;
  cw := FWidth - 212 - 312 - 40;
  if cw < 100 then Exit;
  Txt('流媒体', cx, cy, 200, 19, FTheme.Text, True);
  Txt('RTMP / RTSP 推流、拉流录制与内置中继服务', cx, cy + 28, cw, 12, FTheme.Text2);
  cy += 54;
  Pill('tab_stream_0', '推流', cx, cy, 78, FStreamTab = 0);
  Pill('tab_stream_1', '拉流', cx + 86, cy, 78, FStreamTab = 1);
  Pill('tab_stream_2', '中继服务', cx + 172, cy, 100, FStreamTab = 2);
  Inc(cy, 42);
  bodyH := FHeight - 102 - 16 - cy;
  case FStreamTab of
    0: PaintStreamPush(cx, cy, cw, bodyH);
    1: PaintStreamPull(cx, cy, cw, bodyH);
  else
    PaintStreamServer(cx, cy, cw, bodyH);
  end;
end;

procedure TMediaShell.PaintStreamPush(X, Y, W, H: Integer);
var
  cfgH, logY, i: Integer;
  proto: string;
begin
  cfgH := 292;
  Card(X, Y, W, cfgH, FTheme.Surface, 14);
  Txt('推流到 RTMP / RTSP 服务器', X + 18, Y + 14, W - 36, 14, FTheme.Text, True);
  Txt('使用原生 Z-MediaKit 推流客户端，按实时时间轴或尽快发送', X + 18, Y + 36, W - 36, 11, FTheme.Muted, False, maLeft, True);
  Field('push_in', X + 18, Y + 62, W - 18 - 18 - 72 - 12, '待推流媒体文件', 'MP4 / MKV / FLAC');
  Button('br_push_in', '浏览', X + W - 18 - 72, Y + 80, 72, 34, 0);
  Field('push_url', X + 18, Y + 120, W - 36, '推流服务器 URL', 'rtmp://127.0.0.1:1935/live/demo');
  proto := FVal('pushproto', 'rtmp');
  Txt('协议', X + 18, Y + 184, 44, 11.5, FTheme.Text2);
  Pill('pushproto_rtmp', 'RTMP', X + 66, Y + 179, 70, proto = 'rtmp');
  Pill('pushproto_rtsp', 'RTSP', X + 142, Y + 179, 70, proto = 'rtsp');
  Toggle('pushrt', X + 232, Y + 182, FBool('pushrt', True), '实时发送（按原始时间轴）');
  Txt('实时发送会按源文件时间轴推送，关闭后尽快发送；推流过程中可在底部任务条取消。',
    X + 18, Y + 220, W - 36, 11, FTheme.Muted, False, maLeft, True);
  Button('push_start', IfV(FTask <> nil, '任务运行中', '开始推流'), X + W - 140, Y + cfgH - 48, 122, 36, 1, FTask = nil);
  Button('push_stop', '取消推流', X + W - 250, Y + cfgH - 48, 102, 36, 2, FTask <> nil);

  logY := Y + cfgH + 14;
  Card(X, logY, W, Y + H - logY, FTheme.Surface, 14);
  Txt('推流日志与结果', X + 18, logY + 12, 220, 13, FTheme.Text, True);
  Txt(IfV(FLastOK, '最近成功', IfV(FLastResultKind = '', '等待任务', '最近失败')),
    X + W - 170, logY + 14, 152, 11.5,
    IfV(FLastOK, FTheme.Success, IfV(FLastResultKind = '', FTheme.Muted, FTheme.Danger)), True, maRight);
  FSurface.Paragraph(FLastSummary, X + 18, logY + 36, W - 36, 11.5, FTheme.Text2, False, 1.4);
  if FLastDetail <> '' then
    FSurface.Paragraph(FLastDetail, X + 18, logY + 60, W - 36, 10.5, FTheme.Muted, False, 1.35);
  LogBox(X + 18, logY + 90, W - 36, Y + H - logY - 108, FStreamLog,
    '填写本地媒体和推流地址后开始推流；可先到“中继服务”启动本地 RTMP 服务器做环回。');
  i := 0;
end;

procedure TMediaShell.PaintStreamPull(X, Y, W, H: Integer);
var
  cfgH, logY, dur: Integer;
  proto: string;
begin
  cfgH := 330;
  Card(X, Y, W, cfgH, FTheme.Surface, 14);
  Txt('拉流录制', X + 18, Y + 14, W - 36, 14, FTheme.Text, True);
  Txt('从 RTMP/RTSP 地址接收音视频样本，写入 MP4/MKV 后可在播放器预览', X + 18, Y + 36, W - 36, 11, FTheme.Muted, False, maLeft, True);
  Field('pull_url', X + 18, Y + 62, W - 36, '拉流地址', 'rtmp://127.0.0.1:1935/live/demo');
  Field('pull_out', X + 18, Y + 118, W - 18 - 18 - 72 - 12, '输出文件（.mkv / .mp4）', '例如 D:\\Media\\capture.mkv');
  Button('br_pull_out', '另存为', X + W - 18 - 72, Y + 136, 72, 34, 0);
  proto := FVal('pullproto', 'rtmp');
  Txt('协议', X + 18, Y + 182, 44, 11.5, FTheme.Text2);
  Pill('pullproto_rtmp', 'RTMP', X + 66, Y + 177, 70, proto = 'rtmp');
  Pill('pullproto_rtsp', 'RTSP', X + 142, Y + 177, 70, proto = 'rtsp');
  dur := Max(1, FInt('pulldur', 8));
  Txt('时长上限', X + 240, Y + 184, 70, 11.5, FTheme.Text2);
  Button('pulldur-', '−', X + 312, Y + 177, 30, 30, 0);
  Txt(IntToStr(dur) + ' 秒', X + 346, Y + 184, 62, 12.5, FTheme.Text, True, maCenter);
  Button('pulldur+', '+', X + 412, Y + 177, 30, 30, 0);
  Toggle('pullauto', X + 18, Y + 224, FBool('pullauto', True), '完成后自动打开播放器预览');
  Txt('拉流先落盘再播放，不承诺超低延迟；无数据超过超时时间会自动结束。',
    X + 18, Y + 260, W - 36, 11, FTheme.Muted, False, maLeft, True);
  Button('pull_start', IfV(FTask <> nil, '任务运行中', '开始拉流'), X + W - 140, Y + cfgH - 48, 122, 36, 1, FTask = nil);
  Button('pull_stop', '取消拉流', X + W - 250, Y + cfgH - 48, 102, 36, 2, FTask <> nil);

  logY := Y + cfgH + 14;
  Card(X, logY, W, Y + H - logY, FTheme.Surface, 14);
  Txt('拉流日志与结果', X + 18, logY + 12, 220, 13, FTheme.Text, True);
  Txt(IfV(FLastOK, '最近成功', IfV(FLastResultKind = '', '等待任务', '最近失败')),
    X + W - 170, logY + 14, 152, 11.5,
    IfV(FLastOK, FTheme.Success, IfV(FLastResultKind = '', FTheme.Muted, FTheme.Danger)), True, maRight);
  FSurface.Paragraph(FLastSummary, X + 18, logY + 36, W - 36, 11.5, FTheme.Text2, False, 1.4);
  if FLastDetail <> '' then
    FSurface.Paragraph(FLastDetail, X + 18, logY + 60, W - 36, 10.5, FTheme.Muted, False, 1.35);
  LogBox(X + 18, logY + 90, W - 36, Y + H - logY - 108, FStreamLog,
    '填写流地址与输出文件后开始拉流；完成后自动打开播放器。');
end;

procedure TMediaShell.PaintStreamServer(X, Y, W, H: Integer);
var
  cfgH, statY, logY: Integer;
  proto: string;
  active: Boolean;
  stats: string;
begin
  cfgH := 238;
  Card(X, Y, W, cfgH, FTheme.Surface, 14);
  Txt('内置流媒体中继服务', X + 18, Y + 14, 300, 14, FTheme.Text, True);
  Txt('在本进程内启动 RTMP 或 RTSP 服务，接收推流并转发给拉流客户端', X + 18, Y + 36, W - 36, 11, FTheme.Muted, False, maLeft, True);
  Field('srvhost', X + 18, Y + 62, Min(250, W - 36), '监听地址', '127.0.0.1');
  Field('srvport', X + 18 + Min(250, W - 36) + 14, Y + 62, 120, '端口', '1935');
  proto := FVal('srvproto', 'rtmp');
  active := SharedStreamServer.Active;
  Txt('协议', X + 18, Y + 122, 44, 11.5, FTheme.Text2);
  Pill('srvproto_rtmp', 'RTMP', X + 66, Y + 117, 74, proto = 'rtmp', not active);
  Pill('srvproto_rtsp', 'RTSP', X + 148, Y + 117, 74, proto = 'rtsp', not active);
  if active then
    Button('srv_toggle', '停止中继服务', X + W - 150, Y + 110, 132, 36, 2)
  else
    Button('srv_toggle', '启动中继服务', X + W - 150, Y + 110, 132, 36, 1);
  Txt('提示：服务运行时可切换到“推流 / 拉流”页，把地址指向本机端口做环回实测。',
    X + 18, Y + 174, W - 36, 11, FTheme.Muted, False, maLeft, True);

  statY := Y + cfgH + 14;
  Card(X, statY, W, 96, FTheme.Surface, 14);
  Txt('服务状态', X + 18, statY + 12, 160, 13, FTheme.Text, True);
  FSurface.FillCircle(X + 122, statY + 21, 4.5, IfV(active, FTheme.Success, FTheme.Muted));
  Txt(IfV(active, '运行中', '未启动'), X + 134, statY + 14, 90, 12,
    IfV(active, FTheme.Success, FTheme.Text2), True);
  stats := SharedStreamServer.StatsText;
  FSurface.Paragraph(stats, X + 18, statY + 38, W - 36, 11.5, FTheme.Text2, False, 1.45);

  logY := statY + 110;
  Card(X, logY, W, Y + H - logY, FTheme.Surface, 14);
  Txt('中继日志', X + 18, logY + 12, 200, 13, FTheme.Text, True);
  LogBox(X + 18, logY + 38, W - 36, Y + H - logY - 56, FStreamLog,
    '服务未启动。选择协议与端口后点击“启动中继服务”。');
  stats := FVal('srvhost', '127.0.0.1');
end;

{ -------------------------------------------------------------------------- }
{ Page: MCP                                                                  }
{ -------------------------------------------------------------------------- }

procedure TMediaShell.PaintProcess;
var
  cx, cy, cw, gap, cardW, cardH, i, y, topoW, ffW, boxY, boxH: Integer;
  ffMode, ffExe, ffState, big: string;
  ffOk: Boolean;
  L: TStringList;
begin
  cx := 232; cy := 80;
  cw := FWidth - 212 - 312 - 40;
  if cw < 100 then Exit;
  ffMode := StudioFfmpegModeNorm;
  ffExe := StudioResolveFfmpegExe;
  ffOk := ffExe <> '';

  Txt('进程总线', cx, cy, 240, 19, FTheme.Text, True);
  Txt('主进程只负责界面与调度；转码、封装、推拉流等重活全部在子进程中执行，zShell 派生、ZIPC + LingoFuse RPC 通讯',
    cx, cy + 28, cw, 12, FTheme.Text2, False, maLeft, True);
  Inc(cy, 54);

  { stat cards }
  gap := 12;
  cardW := (cw - gap * 3) div 4;
  cardH := 82;
  for i := 0 to 3 do
  begin
    y := cy;
    Card(cx + i * (cardW + gap), y, cardW, cardH, FTheme.Surface, 12);
    case i of
      0:
        begin
          Txt('活动 worker 子进程', cx + i * (cardW + gap) + 14, y + 12, cardW - 28, 11, FTheme.Muted);
          Txt(IntToStr(StudioBusLiveWorkers), cx + i * (cardW + gap) + 14, y + 30, cardW - 28, 20,
            IfV(StudioBusLiveWorkers > 0, FTheme.Success, FTheme.Text), True);
          Txt('独立进程 · 任务结束即回收', cx + i * (cardW + gap) + 14, y + 58, cardW - 28, 10.5, FTheme.Text2, False, maLeft, True);
        end;
      1:
        begin
          Txt('累计派生', cx + i * (cardW + gap) + 14, y + 12, cardW - 28, 11, FTheme.Muted);
          Txt(IntToStr(StudioBusSpawns), cx + i * (cardW + gap) + 14, y + 30, cardW - 28, 20, FTheme.Text, True);
          Txt('zShell (Z.ShellRunner)', cx + i * (cardW + gap) + 14, y + 58, cardW - 28, 10.5, FTheme.Text2, False, maLeft, True);
        end;
      2:
        begin
          Txt('LingoFuse RPC 调用', cx + i * (cardW + gap) + 14, y + 12, cardW - 28, 11, FTheme.Muted);
          Txt(IntToStr(StudioBusRpcCalls), cx + i * (cardW + gap) + 14, y + 30, cardW - 28, 20, FTheme.Text, True);
          Txt('ZIPC 共享内存 + 消息队列', cx + i * (cardW + gap) + 14, y + 58, cardW - 28, 10.5, FTheme.Text2, False, maLeft, True);
        end;
      3:
        begin
          Txt('FFmpeg 桥接策略', cx + i * (cardW + gap) + 14, y + 12, cardW - 28, 11, FTheme.Muted);
          if ffMode = 'off' then big := '关闭'
          else if ffMode = 'always' then big := '强制'
          else big := '自动';
          Txt(big, cx + i * (cardW + gap) + 14, y + 30, cardW - 28, 20,
            IfV(ffMode = 'off', FTheme.Text, IfV(ffOk, FTheme.Success, FTheme.Warning)), True);
          Txt(IfV(ffOk, 'ffmpeg.exe 已找到 · 点击顶部芯片切换', '未找到 ffmpeg.exe · 放入程序目录'), cx + i * (cardW + gap) + 14, y + 58, cardW - 28, 10.5, FTheme.Text2, False, maLeft, True);
        end;
    end;
  end;
  Inc(cy, cardH + 14);

  { topology + ffmpeg policy }
  gap := 12;
  topoW := (cw - gap) * 56 div 100;
  ffW := cw - gap - topoW;
  cardH := 186;
  Card(cx, cy, topoW, cardH, FTheme.Surface, 12);
  Txt('进程拓扑', cx + 16, cy + 12, 160, 14, FTheme.Text, True);
  { host box }
  boxY := cy + 46;
  FSurface.FillRoundRect(cx + 16, boxY, 136, 62, 8, FTheme.AccentSoft);
  FSurface.StrokeRoundRect(cx + 16, boxY, 136, 62, 8, TAlpha(FTheme.Accent, 130), 1);
  Txt('宿主进程 · UI', cx + 26, boxY + 10, 118, 12, FTheme.Accent, True, maLeft, True);
  Txt('调度 / 检查器 / MCP', cx + 26, boxY + 28, 118, 10.5, FTheme.Text2, False, maLeft, True);
  Txt('PID ' + IntToStr(Windows.GetCurrentProcessId), cx + 26, boxY + 44, 118, 10.5, FTheme.Muted);
  { child boxes }
  boxH := 38;
  FSurface.Line(cx + 152, boxY + 31, cx + 178, boxY + 31, FTheme.Accent, 1.5);
  FSurface.Line(cx + 178, boxY + 19, cx + 178, boxY + 31 + 2 * 44 + 19, FTheme.Accent, 1.5);
  for i := 0 to 2 do
  begin
    y := boxY + i * 44;
    FSurface.Line(cx + 178, y + 19, cx + 198, y + 19, FTheme.Accent, 1.5);
    FSurface.FillRoundRect(cx + 198, y, Min(248, topoW - 214), boxH, 8, FTheme.Surface2);
    FSurface.StrokeRoundRect(cx + 198, y, Min(248, topoW - 214), boxH, 8, FTheme.Border, 1);
    if i = 0 then
      Txt('engine worker · 每个转码/推拉流任务一个子进程',
        cx + 208, y + 10, Min(228, topoW - 234), 10.5, FTheme.Text, False, maLeft, True)
    else if i = 1 then
      Txt('ffmpeg worker · 常驻桥接，唯一可启动 ffmpeg.exe 的进程',
        cx + 208, y + 10, Min(228, topoW - 234), 10.5, FTheme.Text, False, maLeft, True)
    else
      Txt('命令行入口 --worker-bus --role=<engine|ffmpeg>',
        cx + 208, y + 10, Min(228, topoW - 234), 10.5, FTheme.Text2, False, maLeft, True);
  end;
  Txt('zShell 派生并回收子进程 · ZIPC 队列 zms_<pid>_<n> · RPC 通道 lingofuse.call',
    cx + 16, cy + cardH - 22, topoW - 32, 10.5, FTheme.Muted, False, maLeft, True);

  Card(cx + topoW + gap, cy, ffW, cardH, FTheme.Surface, 12);
  Txt('FFmpeg 桥接策略', cx + topoW + gap + 16, cy + 12, ffW - 32, 14, FTheme.Text, True);
  Txt('用户可选择是否使用 FFmpeg：原生失败时自动回退，或强制走 FFmpeg',
    cx + topoW + gap + 16, cy + 34, ffW - 32, 11, FTheme.Text2, False, maLeft, True);
  Pill('ffmode_off', '关闭 off', cx + topoW + gap + 16, cy + 60, 62, ffMode = 'off');
  Pill('ffmode_auto', '自动 auto', cx + topoW + gap + 84, cy + 60, 68, ffMode = 'auto');
  Pill('ffmode_always', '强制 always', cx + topoW + gap + 158, cy + 60, 92, ffMode = 'always');
  if ffOk then
  begin
    ffState := ffExe;
    Txt('可执行文件：' + ffState, cx + topoW + gap + 16, cy + 102, ffW - 32, 11, FTheme.Text2, False, maLeft, True);
    Txt('状态：就绪 · 由独立 ffmpeg 子进程执行命令行', cx + topoW + gap + 16, cy + 122, ffW - 32, 11, FTheme.Success, False, maLeft, True);
  end
  else
  begin
    Txt('可执行文件：未找到', cx + topoW + gap + 16, cy + 102, ffW - 32, 11, FTheme.Warning, True, maLeft, True);
    Txt('请把 ffmpeg.exe 放到程序目录，或 --ffmpeg=<路径> 指定', cx + topoW + gap + 16, cy + 122, ffW - 32, 10.5, FTheme.Text2, False, maLeft, True);
  end;
  Txt('off = 仅原生  ·  auto = 原生优先失败回退  ·  always = 直接 FFmpeg',
    cx + topoW + gap + 16, cy + 148, ffW - 32, 10.5, FTheme.Muted, False, maLeft, True);
  Inc(cy, cardH + 14);

  { trace log }
  cardH := Max(120, FHeight - 102 - 16 - cy);
  Card(cx, cy, cw, cardH, FTheme.Surface, 12);
  Txt('最近进程总线轨迹', cx + 16, cy + 12, 220, 14, FTheme.Text, True);
  Txt('spawn / rpc / stop · 最多保留最近 64 条', cx + cw - 286, cy + 14, 270, 10.5, FTheme.Muted, False, maRight, True);
  L := TStringList.Create;
  try
    StudioTraceGet(L);
    LogBox(cx + 14, cy + 38, cw - 28, cardH - 54, L,
      '暂无轨迹：执行一次视频/音频转码任务后，这里会出现子进程派生、LingoFuse RPC 调用与回收记录。');
  finally
    L.Free;
  end;
end;

procedure TMediaShell.PaintInspectorProcess(X, Y, W, H: Integer);
var
  iy: Integer;
  ffMode, ffExe: string;
  ffOk: Boolean;
begin
  iy := Y;
  ffMode := StudioFfmpegModeNorm;
  ffExe := StudioResolveFfmpegExe;
  ffOk := ffExe <> '';

  Txt('宿主与调度', X, iy, W, 14, FTheme.Text, True); Inc(iy, 24);
  Card(X, iy, W, 142, FTheme.Surface, 10);
  Txt('宿主进程 PID', X + 12, iy + 10, W - 24, 10.5, FTheme.Muted);
  Txt(IntToStr(Windows.GetCurrentProcessId), X + 12, iy + 26, W - 24, 13, FTheme.Text, True);
  Txt('媒体引擎', X + 12, iy + 48, W - 24, 10.5, FTheme.Muted);
  Txt('Z-MediaKit v3 · 纯 Pascal 原生', X + 12, iy + 64, W - 24, 11.5, FTheme.Text2, False, maLeft, True);
  Txt('子进程派生', X + 12, iy + 86, W - 24, 10.5, FTheme.Muted);
  Txt('zShell · Z.ShellRunner', X + 12, iy + 102, W - 24, 11.5, FTheme.Text2, False, maLeft, True);
  Txt('跨进程通讯', X + 12, iy + 124, W - 24, 10.5, FTheme.Muted);
  Txt('ZIPC 队列 + lingofuse.call', X + 110, iy + 124, W - 122, 10.5, FTheme.Text2, False, maLeft, True);
  Inc(iy, 158);

  Txt('FFmpeg 桥接', X, iy, W, 14, FTheme.Text, True); Inc(iy, 24);
  Card(X, iy, W, 92, FTheme.Surface, 10);
  Txt('当前策略', X + 12, iy + 10, W - 24, 10.5, FTheme.Muted);
  Txt(ffMode, X + 12, iy + 26, W - 24, 13, FTheme.Accent, True);
  Txt('可执行文件', X + 12, iy + 50, W - 24, 10.5, FTheme.Muted);
  if ffOk then
    Txt(ExtractFileName(ffExe), X + 12, iy + 66, W - 24, 11.5, FTheme.Success, True, maLeft, True)
  else
    Txt('未找到 ffmpeg.exe', X + 12, iy + 66, W - 24, 11.5, FTheme.Warning, True, maLeft, True);
  Inc(iy, 108);

  Txt('策略说明', X, iy, W, 14, FTheme.Text, True); Inc(iy, 24);
  FSurface.Paragraph('off：只使用原生 Z-MediaKit 子进程。' + #13#10 +
    'auto：优先原生子进程，失败且找到 ffmpeg.exe 时自动交给 FFmpeg 桥接子进程。' + #13#10 +
    'always：转码任务直接交给 FFmpeg 桥接子进程。',
    X, iy, W, 11.5, FTheme.Text2, False, 1.55);
end;

procedure TMediaShell.ApplyFfmpegMode(const AMode: string);
begin
  StudioFfmpegMode := AMode;

  SetF('ffmpegmode', StudioFfmpegModeNorm);

  if StudioFfmpegModeNorm = 'off' then
    Toast('FFmpeg 桥接：关闭（仅原生子进程）')
  else if StudioFfmpegModeNorm = 'always' then
    Toast('FFmpeg 桥接：强制（转码走 FFmpeg 子进程）')
  else
    Toast('FFmpeg 桥接：自动（原生失败时回退）');
  Invalidate;
end;
procedure TMediaShell.PaintMcp;
var
  cx, cy, cw, topH, metW, y, i, col, row, tx, ty, toolsW, logX, logW, cardH: Integer;
  running: Boolean;
  host, token: string;
  port: Integer;
begin
  cx := 232; cy := 80;
  cw := FWidth - 212 - 312 - 40;
  if cw < 100 then Exit;
  Txt('MCP · Agent', cx, cy, 240, 19, FTheme.Text, True);
  Txt('内置原生 MCP 服务，让 Z-AgentHub 与智能体调用桌面同一套媒体能力', cx, cy + 28, cw, 12, FTheme.Text2);
  cy += 54;

  running := (FMCPHttp <> nil) and FMCPHttp.Started;
  host := FVal('mcp_host', '127.0.0.1');
  port := FInt('mcp_port', 19931);
  token := FVal('mcp_token', '');

  topH := 150;
  Card(cx, cy, cw, topH, FTheme.Surface, 14);
  FSurface.FillCircle(cx + 26, cy + 26, 6, IfV(running, FTheme.Success, FTheme.Muted));
  Txt('MCP HTTP 服务', cx + 40, cy + 14, 220, 14, FTheme.Text, True);
  Txt(IfV(running, '运行中 · 监听 ' + host + ':' + IntToStr(port),
    '未启动 · 默认 127.0.0.1:' + IntToStr(port)), cx + 40, cy + 38, Max(240, cw - 220), 11.5,
    IfV(running, FTheme.Success, FTheme.Text2), False, maLeft, True);
  if running then
    Button('mcp_toggle', '停止 MCP 服务', cx + cw - 148, cy + 14, 130, 34, 2)
  else
    Button('mcp_toggle', '启动 MCP 服务', cx + cw - 148, cy + 14, 130, 34, 1);

  Field('mcp_host', cx + 18, cy + 62, Min(180, cw div 4), '监听地址', '127.0.0.1');
  Field('mcp_port', cx + 18 + Min(180, cw div 4) + 12, cy + 62, 96, '端口', '19931');
  Field('mcp_token', cx + 18 + Min(180, cw div 4) + 12 + 108, cy + 62,
    Max(140, cw - (18 + Min(180, cw div 4) + 12 + 108) - 154), 'Bearer Token', 'zms-local-…');
  Button('mcp_copy', '复制端点信息', cx + cw - 128, cy + 80, 110, 34, 0);
  if running then
    Txt('Endpoint: ' + FMCPHttp.Url, cx + 18, cy + 118, cw - 36, 11.5, FTheme.Accent, True, maLeft, True)
  else
    Txt('Endpoint: http://' + host + ':' + IntToStr(port) + '/mcp · 启动后可被 Z-AgentHub 发现调用',
      cx + 18, cy + 118, cw - 36, 11.5, FTheme.Text2, False, maLeft, True);

  y := cy + topH + 14;
  { metrics row }
  metW := (cw - 14 * 3) div 4;
  for i := 0 to 3 do
  begin
    Card(cx + i * (metW + 14), y, metW, 64, FTheme.Surface, 10);
    case i of
      0: Txt('工具数', cx + i * (metW + 14) + 14, y + 10, metW - 28, 10.5, FTheme.Muted);
      1: Txt('HTTP 请求数', cx + i * (metW + 14) + 14, y + 10, metW - 28, 10.5, FTheme.Muted);
      2: Txt('工具错误数', cx + i * (metW + 14) + 14, y + 10, metW - 28, 10.5, FTheme.Muted);
      3: Txt('工具调用数', cx + i * (metW + 14) + 14, y + 10, metW - 28, 10.5, FTheme.Muted);
    end;
    case i of
      0: Txt(IntToStr(MCP_TOOL_COUNT), cx + i * (metW + 14) + 14, y + 26, metW - 28, 18, FTheme.Text, True);
      1: if FMCPCore <> nil then Txt(IntToStr(FMCPCore.RequestCount), cx + i * (metW + 14) + 14, y + 26, metW - 28, 18, FTheme.Text, True) else Txt('0', cx + i * (metW + 14) + 14, y + 26, metW - 28, 18, FTheme.Text, True);
      2: if FMCPCore <> nil then Txt(IntToStr(FMCPCore.ToolErrorCount), cx + i * (metW + 14) + 14, y + 26, metW - 28, 18, IfV(FMCPCore.ToolErrorCount > 0, FTheme.Danger, FTheme.Text), True) else Txt('0', cx + i * (metW + 14) + 14, y + 26, metW - 28, 18, FTheme.Text, True);
      3: if FMCPCore <> nil then Txt(IntToStr(FMCPCore.ToolCallCount), cx + i * (metW + 14) + 14, y + 26, metW - 28, 18, FTheme.Text, True) else Txt('0', cx + i * (metW + 14) + 14, y + 26, metW - 28, 18, FTheme.Text, True);
    end;
    case i of
      0: Txt('mediakit_* 原生注册', cx + i * (metW + 14) + 14, y + 46, metW - 28, 10.5, FTheme.Text2);
      1: Txt('本次服务累计', cx + i * (metW + 14) + 14, y + 46, metW - 28, 10.5, FTheme.Text2);
      2: Txt('本次服务累计', cx + i * (metW + 14) + 14, y + 46, metW - 28, 10.5, FTheme.Text2);
      3: Txt('本次服务累计', cx + i * (metW + 14) + 14, y + 46, metW - 28, 10.5, FTheme.Text2);
    end;
  end;
  y += 64 + 14;

  cardH := FHeight - 102 - 16 - y;
  if cw >= 760 then
  begin
    toolsW := (cw - 14) * 56 div 100;
    logX := cx + toolsW + 14;
    logW := cw - toolsW - 14;
  end
  else
  begin
    toolsW := cw;
    logX := cx;
    logW := 0;
  end;
  Card(cx, y, toolsW, cardH, FTheme.Surface, 14);
  Txt('工具清单', cx + 18, y + 12, 150, 13, FTheme.Text, True);
  Txt(IntToStr(MCP_TOOL_COUNT) + ' 个 mediakit_* 工具', cx + toolsW - 188, y + 14, 170, 11, FTheme.Muted, False, maRight, True);
  for i := 0 to 12 do
  begin
    if cw >= 760 then
    begin
      col := i mod 2;
      row := i div 2;
      tx := cx + 18 + col * ((toolsW - 36 + 12) div 2 + 4);
      ty := y + 40 + row * ((cardH - 52) div 7);
      if ty + 38 > y + cardH - 4 then Continue;
      FSurface.FillCircle(tx + 5, ty + 11, 3.5, FTheme.Accent);
      Txt(cToolNames[i], tx + 16, ty, (toolsW - 40) div 2 - 16, 11.5, FTheme.Text, True, maLeft, True);
      Txt(cToolDescs[i], tx + 16, ty + 17, (toolsW - 40) div 2 - 16, 10.2, FTheme.Muted, False, maLeft, True);
    end
    else
    begin
      ty := y + 40 + i * Max(22, (cardH - 52) div 13);
      if ty + 20 > y + cardH - 4 then Continue;
      FSurface.FillCircle(cx + 23, ty + 8, 3, FTheme.Accent);
      Txt(cToolNames[i], cx + 34, ty, toolsW - 180, 11, FTheme.Text, True, maLeft, True);
      Txt(cToolDescs[i], cx + toolsW - 154, ty, 136, 10.2, FTheme.Muted, False, maRight, True);
    end;
  end;

  if logW > 0 then
  begin
    Card(logX, y, logW, cardH, FTheme.Surface, 14);
    Txt('最近请求日志', logX + 18, y + 12, 180, 13, FTheme.Text, True);
    LogBox(logX + 14, y + 38, logW - 28, cardH - 54, FMcpLogs,
      '服务启动后，initialize、tools/list、tools/call 等请求会记录在这里。');
  end
  else
  begin
    y += cardH + 14;
    Card(cx, y, cw, Max(80, FHeight - 102 - 16 - y), FTheme.Surface, 14);
    Txt('最近请求日志', cx + 18, y + 12, 180, 13, FTheme.Text, True);
    LogBox(cx + 14, y + 38, cw - 28, Max(30, FHeight - 102 - 16 - y - 54), FMcpLogs,
      '服务启动后，initialize、tools/list、tools/call 等请求会记录在这里。');
  end;
end;

{ -------------------------------------------------------------------------- }
{ Page: About                                                                }
{ -------------------------------------------------------------------------- }

procedure TMediaShell.PaintAbout;
const
  features: array[0..5] of string = (
    '子进程媒体任务|转码 / 推拉流等重活由 zShell 派生的 worker 子进程执行',
    '可选 FFmpeg 桥接|off / auto / always 三档，专用子进程驱动 ffmpeg 命令行',
    '视频与音频转码|原生 H.264/H.265 与 MP3/AAC/FLAC/Opus，批量队列可调',
    '本地播放与流媒体|RTMP/RTSP 推拉流、拉流落盘预览与内置中继服务',
    'ZIPC + LingoFuse|共享内存消息队列承载跨进程 RPC：lingofuse.call',
    '原生 MCP|13 个 mediakit_* 工具，HTTP + Bearer，直连 Z-AgentHub');
var
  cx, cy, cw, gap, cardW, cardH, i, r, y: Integer;
  parts: array[0..1] of string;
begin
  cx := 232; cy := 80;
  cw := FWidth - 212 - 312 - 40;
  if cw < 100 then Exit;
  Txt('关于', cx, cy, 200, 19, FTheme.Text, True);
  cy += 38;

  Card(cx, cy, cw, 138, FTheme.Surface, 12);
  FSurface.FillRoundRect(cx, cy + 1, 4, 136, 2, FTheme.Accent);
  FSurface.FillRoundRect(cx + 20, cy + 20, 40, 40, 10, FTheme.Accent);
  Txt('▶', cx + 30, cy + 28, 20, 18, MediaRGB(255, 255, 255), True, maCenter);
  Txt('Z-MediaStudio 3.0', cx + 74, cy + 18, cw - 90, 22, FTheme.Text, True);
  Txt('基于纯 Pascal 原生 Z-MediaKit 的多进程全能媒体工作台 · 界面由 GDI+ 渲染主壳自绘',
    cx + 74, cy + 52, cw - 90, 12, FTheme.Text2, False, maLeft, True);
  Txt('v3：全部重活子进程化 · ZIPC + LingoFuse · zShell 调度 · 可选 FFmpeg 桥接 · 原生 MCP',
    cx + 74, cy + 76, cw - 90, 11.5, FTheme.Accent, False, maLeft, True);
  Txt('版本 3.0.0 · 引擎 Z-MediaKit · 许可证 GPL-3.0-or-later · 全开源',
    cx + 74, cy + 102, cw - 90, 11, FTheme.Muted, False, maLeft, True);
  Inc(cy, 154);

  Txt('功能矩阵', cx, cy, 200, 14, FTheme.Text, True);
  Inc(cy, 24);
  gap := 14;
  cardW := (cw - gap) div 2;
  cardH := 58;
  for i := 0 to 5 do
  begin
    r := cx + (i mod 2) * (cardW + gap);
    y := cy + (i div 2) * (cardH + 10);
    parts[0] := features[i];
    parts[1] := '';
    if Pos('|', parts[0]) > 0 then
    begin
      parts[1] := Copy(parts[0], Pos('|', parts[0]) + 1, Length(parts[0]));
      parts[0] := Copy(parts[0], 1, Pos('|', parts[0]) - 1);
    end;
    Card(r, y, cardW, cardH, FTheme.Surface, 10);
    FSurface.FillRoundRect(r + 14, y + 14, 4, 14, 2, FTheme.Accent);
    Txt(parts[0], r + 28, y + 10, cardW - 42, 12.5, FTheme.Text, True, maLeft, True);
    Txt(parts[1], r + 28, y + 31, cardW - 42, 10.8, FTheme.Text2, False, maLeft, True);
  end;
  Inc(cy, 3 * (cardH + 10) + 8);

  { links and architecture }
  cardW := (cw - gap) div 2;
  cardH := Max(120, FHeight - 102 - 16 - cy);
  if cardH > 150 then cardH := 150;
  Card(cx, cy, cardW, cardH, FTheme.Surface, 12);
  Txt('开源与链接', cx + 16, cy + 12, cardW - 32, 13, FTheme.Text, True);
  Txt('GitHub', cx + 16, cy + 40, 72, 11, FTheme.Muted);
  Txt('github.com/PassByYou888/Z-MediaStudio', cx + 86, cy + 40, cardW - 102, 11.5, FTheme.Accent, False, maLeft, True);
  Txt('Gitee', cx + 16, cy + 64, 72, 11, FTheme.Muted);
  Txt('gitee.com/passbyyou888/Z-MediaStudio', cx + 86, cy + 64, cardW - 102, 11.5, FTheme.Accent, False, maLeft, True);
  Txt('网站', cx + 16, cy + 88, 72, 11, FTheme.Muted);
  Txt('zpascal.net/capability/z-mediastudio.html', cx + 86, cy + 88, cardW - 102, 11.5, FTheme.Accent, False, maLeft, True);
  Txt('上游', cx + 16, cy + 112, 72, 11, FTheme.Muted);
  Txt('Z-MediaKit · ZIPC · LingoFuse · zShell', cx + 86, cy + 112, cardW - 102, 11.5, FTheme.Text2, False, maLeft, True);
  if cardH > 124 then
  begin
    Txt('FFmpeg 为可选外部后端（独立桥接子进程），不随安装包捆绑', cx + 16, cy + 132, cardW - 32, 10, FTheme.Muted, False, maLeft, True);
  end;

  r := cx + cardW + gap;
  Card(r, cy, cardW, cardH, FTheme.Surface, 12);
  Txt('界面与架构', r + 16, cy + 12, cardW - 32, 13, FTheme.Text, True);
  Txt('宿主：LCL 窗体 (.lfm + .pas) + PaintBox，GDI+ 自绘七页', r + 16, cy + 40, cardW - 32, 11.5, FTheme.Text2, False, maLeft, True);
  Txt('调度：zShell 派生子进程；ZIPC + LingoFuse 跨进程 RPC', r + 16, cy + 62, cardW - 32, 11.5, FTheme.Text2, False, maLeft, True);
  Txt('后端：Z-MediaKit 原生 worker / FFmpeg 桥接 worker', r + 16, cy + 84, cardW - 32, 11.5, FTheme.Text2, False, maLeft, True);
  Txt('交付：安装程序离线安装，全开源 GPL-3.0-or-later', r + 16, cy + 106, cardW - 32, 11.5, FTheme.Text2, False, maLeft, True);
  if cardH > 124 then
  begin
    Txt('设计 Tokens：MediaKitStudio.Theme + docs/DESIGN.md', r + 16, cy + 128, cardW - 32, 10, FTheme.Muted, False, maLeft, True);
  end;
end;

{ -------------------------------------------------------------------------- }
{ Input / editing                                                            }
{ -------------------------------------------------------------------------- }

procedure TMediaShell.BeginEdit(const AId: string);
var
  r: TRect;
begin
  if FEdit = nil then Exit;
  if (AId = '') or (FEdit = nil) then Exit;
  if FActiveEdit <> '' then CommitEdit;
  if not GetRect('ed_' + AId, r) then Exit;
  FActiveEdit := AId;
  FEdit.Text := FVal(AId, '');
  FEdit.SetBounds(r.Left + 2, r.Top + 1, Max(20, r.Right - r.Left - 4), r.Bottom - r.Top - 2);
  FEdit.Visible := True;
  FEdit.BringToFront;
  FEdit.SetFocus;
  FEdit.SelectAll;
  RefreshTheme;
  Invalidate;
end;

procedure TMediaShell.CommitEdit(ACancel: Boolean);
var
  id, v: string;
begin
  if FActiveEdit = '' then Exit;
  id := FActiveEdit;
  FActiveEdit := '';
  if FEdit <> nil then
  begin
    if not ACancel then
    begin
      v := Trim(FEdit.Text);
      if id = 'muxfps' then
        SetF(id, IntToStr(Max(1, Min(120, StrToIntDef(v, 30)))))
      else
        SetF(id, v);
    end;
    FEdit.Visible := False;
  end;
  Invalidate;
end;

procedure TMediaShell.EditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    CommitEdit(False);
    Key := 0;
  end
  else if Key = VK_ESCAPE then
  begin
    CommitEdit(True);
    Key := 0;
  end;
end;

procedure TMediaShell.EditExit;
begin
  if FActiveEdit <> '' then
    CommitEdit(False);
end;

procedure TMediaShell.MouseDown(AX, AY: Integer; AButton: TMouseButton);
var
  id: string;
begin
  if (FActiveEdit <> '') then
    CommitEdit(False);
  id := FindHit(AX, AY);
  if id = '' then
    Exit;
  if Copy(id, 1, 3) = 'ed_' then
  begin
    BeginEdit(Copy(id, 4, Length(id)));
    Exit;
  end;
  if Copy(id, 1, 4) = 'sld_' then
  begin
    FDragId := id;
    UpdateSliderValue(id, AX);
    Exit;
  end;
  DoClick(id);
end;

procedure TMediaShell.MouseMove(AX, AY: Integer; AShift: TShiftState);
begin
  if FDragId <> '' then
    UpdateSliderValue(FDragId, AX);
end;

procedure TMediaShell.MouseUp(AX, AY: Integer);
begin
  FDragId := '';
  Invalidate;
end;

procedure TMediaShell.UpdateSliderValue(const AId: string; AX: Integer);
var
  r: TRect;
  v: Single;
begin
  if not GetRect(AId, r) then Exit;
  v := Math.Max(0, Math.Min(1, (AX - r.Left) / Math.Max(1, r.Right - r.Left)));
  if AId = 'sld_pos' then
  begin
    if SharedPlayback.Snapshot.DurationSeconds > 0 then
      SharedPlayback.Seek(v * SharedPlayback.Snapshot.DurationSeconds, FLastDetail);
  end
  else if AId = 'sld_vol' then
    SharedPlayback.SetVolume(v)
  else if AId = 'sld_vq' then
    SetF('vq', IntToStr(Round(18 + v * 18)));
  Invalidate;
end;

procedure TMediaShell.BrowseField(const AField: string; ASave: Boolean;
  const AFilter: string);
var
  d: TCommonDialog;
  fd: TFileDialog;
  v: string;
begin
  if ASave then
    d := FDlgSave
  else
    d := FDlgOpen;
  if d = nil then Exit;
  if not (d is TFileDialog) then Exit;
  fd := TFileDialog(d);
  fd.Filter := AFilter;
  fd.Title := '选择文件';
  v := FVal(AField, '');
  if (v <> '') and (ExtractFileDir(v) <> '') and DirectoryExists(ExtractFileDir(v)) then
  begin
    if fd is TOpenDialog then
      TOpenDialog(fd).InitialDir := ExtractFileDir(v)
    else if fd is TSaveDialog then
      TSaveDialog(fd).InitialDir := ExtractFileDir(v);
  end;
  if (v <> '') then
    fd.FileName := ExtractFileName(v);
  if not fd.Execute then
    Exit;
  SetF(AField, fd.FileName);
  if AField = 'vin' then
  begin
    if FVal('vout', '') = '' then
      DeriveOutputIfEmpty('vin', 'vout', '_out', FVal('vfmt', 'mp4'));
  end
  else if AField = 'ain' then
  begin
    if FVal('aout', '') = '' then
    begin
      case FVal('acodec', 'mp3') of
        'flac': SetF('aout', ChangeFileExt(fd.FileName, '_out.flac'));
        'opus': SetF('aout', ChangeFileExt(fd.FileName, '_out.mkv'));
      else
        SetF('aout', ChangeFileExt(fd.FileName, '_out.mp4'));
      end;
    end;
  end;
  Invalidate;
end;

procedure TMediaShell.DeriveOutputIfEmpty(const AInField, AOutField, ASuffix, AExt: string);
var
  inp, outp: string;
begin
  inp := FVal(AInField, '');
  outp := FVal(AOutField, '');
  if (inp <> '') and (outp = '') then
    SetF(AOutField, ChangeFileExt(inp, ASuffix + '.' + AExt));
end;

{ -------------------------------------------------------------------------- }
{ File dialogs wrappers / sample media                                       }
{ -------------------------------------------------------------------------- }

procedure TMediaShell.GenDemoAndOpen(const AKind: string);
var
  outPath: string;
  r: TStudioOutcome;
begin
  outPath := IncludeTrailingPathDelimiter(GetTempDir) + 'zms_demo_v2.mp4';
  OpGenerateDemo(outPath, 'mp4', 'h264', 'aac', 320, 180, 90, 30, 24, r);
  if not r.Ok then
  begin
    Toast('生成演示样片失败：' + r.Summary);
    Exit;
  end;
  if AKind = 'play' then
    OpenMedia(outPath, True)
  else if AKind = 'field' then
  begin
    SetF('vin', outPath);
    SetF('vout', ChangeFileExt(outPath, '_out.mp4'));
    Toast('已生成演示样片：' + ExtractFileName(outPath));
  end;
end;

procedure TMediaShell.OpenMedia(const AFileName: string; APlay: Boolean);
var
  err: string;
  ok: Boolean;
begin
  if not FileExists(AFileName) then
  begin
    Toast('文件不存在：' + AFileName);
    Exit;
  end;
  ok := SharedPlayback.OpenFile(AFileName, err);
  if not ok then
  begin
    Toast('打开媒体失败：' + err);
    FLastOK := False; FLastSummary := '打开媒体失败：' + err; FLastResultKind := 'player';
    Exit;
  end;
  SetF('player_file', AFileName);
  if APlay then
  begin
    ok := SharedPlayback.Play(err);
    if not ok then Toast('播放失败：' + err)
    else Toast('正在播放：' + ExtractFileName(AFileName));
  end
  else
    Toast('已打开：' + ExtractFileName(AFileName));
  SetActivePage(spPlayer);
  Invalidate;
end;

{ -------------------------------------------------------------------------- }
{ Actions                                                                    }
{ -------------------------------------------------------------------------- }

procedure TMediaShell.SetActivePage(APage: TShellPage);
begin
  if FPage <> APage then
  begin
    FPage := APage;
    Invalidate;
  end;
end;

procedure TMediaShell.SetStartupScreen(APage: Integer; ADark: Boolean; ATab: Integer);
begin
  SetTheme(ADark);
  case APage of
    1: FPage := spPlayer;
    2: begin FPage := spConvert; FConvTab := Max(0, Min(2, ATab)); end;
    3: begin FPage := spStream; FStreamTab := Max(0, Min(2, ATab)); end;
    4: FPage := spProcess;
    5: FPage := spMcp;
    6: FPage := spAbout;
  else FPage := spOverview;
  end;
  Invalidate;
end;

function TMediaShell.QueueCounts(out AWait, ARun, ADone, AFail: Integer): string;
var i: Integer;
begin
  AWait := 0; ARun := 0; ADone := 0; AFail := 0;
  for i := 0 to High(FQueue) do
    case FQueue[i].Status of
      qsPending: Inc(AWait);
      qsRunning: Inc(ARun);
      qsDone: Inc(ADone);
      qsFailed, qsCancelled: Inc(AFail);
    end;
  Result := Format('%d / %d / %d / %d', [AWait, ARun, ADone, AFail]);
end;

procedure TMediaShell.SetQueueStatus(AIdx: Integer; ASt: TQueueStatus; const ASummary: string);
begin
  if (AIdx < 0) or (AIdx > High(FQueue)) then Exit;
  FQueue[AIdx].Status := ASt;
  if ASummary <> '' then
    FQueue[AIdx].Summary := ASummary;
end;

procedure TMediaShell.ApplyQueueResult(AIdx: Integer; const AOutcome: TStudioOutcome);
var
  st: TQueueStatus;
  sum: string;
begin
  if (AIdx < 0) or (AIdx > High(FQueue)) then Exit;
  if AOutcome.Ok then
  begin
    st := qsDone;
    sum := Format('%d B', [AOutcome.OutputBytes]);
  end
  else if Pos('取消', AOutcome.Summary) > 0 then
  begin
    st := qsCancelled; sum := '已取消';
  end
  else
  begin
    st := qsFailed; sum := Copy(AOutcome.Summary, 1, 40);
  end;
  FQueue[AIdx].Status := st;
  FQueue[AIdx].Summary := sum;
  FQueue[AIdx].OutputBytes := AOutcome.OutputBytes;
  FQueue[AIdx].OutputFile := AOutcome.OutputFile;
end;

procedure TMediaShell.DoClick(const AId: string);
var
  i, p: Integer;
begin
  if AId = 'theme' then
  begin
    SetTheme(not FTheme.Dark);
    Toast(IfV(FTheme.Dark, '已切换为深色主题', '已切换为浅色主题'));
    Exit;
  end;
  if AId = 'mcp_top' then
  begin
    SetActivePage(spMcp);
    Exit;
  end;
  if Copy(AId, 1, 3) = 'nav' then
  begin
    case StrToIntDef(Copy(AId, 4, 2), 0) of
      1: SetActivePage(spPlayer);
      2: SetActivePage(spConvert);
      3: SetActivePage(spStream);
      4: SetActivePage(spProcess);
      5: SetActivePage(spMcp);
      6: SetActivePage(spAbout);
    else SetActivePage(spOverview);
    end;
    Exit;
  end;
  if AId = 'ov_process' then begin SetActivePage(spProcess); Exit; end;
  if AId = 'ffmpeg_mode' then
  begin
    if StudioFfmpegModeNorm = 'auto' then ApplyFfmpegMode('always')
    else if StudioFfmpegModeNorm = 'always' then ApplyFfmpegMode('off')
    else ApplyFfmpegMode('auto');
    Exit;
  end;
  if AId = 'ffmode_off' then begin ApplyFfmpegMode('off'); Exit; end;
  if AId = 'ffmode_auto' then begin ApplyFfmpegMode('auto'); Exit; end;
  if AId = 'ffmode_always' then begin ApplyFfmpegMode('always'); Exit; end;
  if AId = 'ov_play' then begin SetActivePage(spPlayer); Exit; end;
  if AId = 'ov_video' then begin FConvTab := 0; SetActivePage(spConvert); Exit; end;
  if AId = 'ov_audio' then begin FConvTab := 1; SetActivePage(spConvert); Exit; end;
  if AId = 'ov_stream' then begin FStreamTab := 0; SetActivePage(spStream); Exit; end;
  if AId = 'ov_mcp' then begin SetActivePage(spMcp); Exit; end;
  if Copy(AId, 1, 8) = 'tab_conv' then
  begin
    FConvTab := StrToIntDef(Copy(AId, 10, 1), 0);
    Invalidate;
    Exit;
  end;
  if Copy(AId, 1, 10) = 'tab_stream' then
  begin
    FStreamTab := StrToIntDef(Copy(AId, 12, 1), 0);
    Invalidate;
    Exit;
  end;
  { player }
  if AId = 'pl_open' then
  begin
    BrowseField('player_open_tmp', False, '媒体文件|*.mp4;*.mkv;*.flac;*.m4a;*.mp3;*.wav|所有文件|*.*');
    p := Pos('=', FFields.Values['player_open_tmp']);
    if FFields.Values['player_open_tmp'] <> '' then
    begin
      if FileExists(FVal('player_open_tmp', '')) then
        OpenMedia(FVal('player_open_tmp', ''), False);
    end;
    Exit;
  end;
  if AId = 'pl_demo' then
  begin
    GenDemoAndOpen('play');
    Exit;
  end;
  if AId = 'pl_play' then
  begin
    if SharedPlayback.Snapshot.State = cpsPlaying then
      SharedPlayback.Pause
    else
    begin
      if not SharedPlayback.Play(FLastDetail) then
      begin
        if not SharedPlayback.Snapshot.Opened then
          GenDemoAndOpen('play')
        else
          Toast('播放失败：' + FLastDetail);
      end;
    end;
    Invalidate;
    Exit;
  end;
  if AId = 'pl_stop' then
  begin
    SharedPlayback.Stop;
    Invalidate;
    Exit;
  end;
  { convert video }
  if AId = 'br_vin' then begin BrowseField('vin', False, '视频文件|*.mp4;*.mkv|所有文件|*.*'); Exit; end;
  if AId = 'br_vout' then
  begin
    FDlgSave.Filter := 'MP4 视频|*.mp4|MKV 视频|*.mkv|所有文件|*.*';
    FDlgSave.FileName := ExtractFileName(FVal('vout', 'output.mp4'));
    if FDlgSave.Execute then begin SetF('vout', FDlgSave.FileName); Invalidate; end;
    Exit;
  end;
  if Copy(AId, 1, 5) = 'vfmt_' then begin SetF('vfmt', Copy(AId, 6, 5)); Invalidate; Exit; end;
  if Copy(AId, 1, 4) = 'vvc_' then begin SetF('vvc', Copy(AId, 5, 5)); Invalidate; Exit; end;
  if Copy(AId, 1, 4) = 'vac_' then begin SetF('vac', Copy(AId, 5, 6)); Invalidate; Exit; end;
  if Copy(AId, 1, 4) = 'vbr_' then begin SetF('vbr', Copy(AId, 5, 5)); Invalidate; Exit; end;
  if (AId = 'vq-') or (AId = 'vq+') then
  begin
    p := FInt('vq', 24) + IfV(AId = 'vq+', 1, -1);
    SetF('vq', IntToStr(Max(18, Min(36, p))));
    Invalidate; Exit;
  end;
  if AId = 'v_start' then begin StartVideoTranscode; Exit; end;
  { convert audio }
  if AId = 'br_ain' then begin BrowseField('ain', False, '音频或容器|*.wav;*.mp3;*.aac;*.flac;*.opus;*.mp4;*.mkv|所有文件|*.*'); Exit; end;
  if AId = 'br_aout' then
  begin
    FDlgSave.Filter := '音频容器|*.mp4;*.mkv;*.flac|所有文件|*.*';
    FDlgSave.FileName := ExtractFileName(FVal('aout', 'output.mp4'));
    if FDlgSave.Execute then begin SetF('aout', FDlgSave.FileName); Invalidate; end;
    Exit;
  end;
  if Copy(AId, 1, 8) = 'acodec_' then begin SetF('acodec', Copy(AId, 8, 6)); Invalidate; Exit; end;
  if Copy(AId, 1, 6) = 'arate_' then begin SetF('arate', Copy(AId, 7, 6)); Invalidate; Exit; end;
  if Copy(AId, 1, 4) = 'ach_' then begin SetF('ach', Copy(AId, 5, 2)); Invalidate; Exit; end;
  if Copy(AId, 1, 4) = 'abr_' then begin SetF('abr', Copy(AId, 5, 5)); Invalidate; Exit; end;
  if AId = 'a_add' then begin AddAudioQueue; Exit; end;
  if AId = 'a_start' then begin StartAudioBatch; Exit; end;
  if AId = 'a_cancel' then begin CancelTask; FBatchRunning := False; Exit; end;
  if AId = 'a_clear' then
  begin
    if FTask <> nil then Toast('队列正在执行，请先取消')
    else begin FQueue := nil; Toast('队列已清空'); Invalidate; end;
    Exit;
  end;
  { mux / demux }
  if AId = 'br_mux_v' then begin BrowseField('mux_v', False, 'H.264/H.265 裸流|*.h264;*.264;*.h265;*.265;*.hevc|所有文件|*.*'); Exit; end;
  if AId = 'br_mux_a' then begin BrowseField('mux_a', False, '音频裸流|*.aac;*.adts;*.mp3;*.flac;*.opus|所有文件|*.*'); Exit; end;
  if AId = 'br_mux_out' then
  begin
    FDlgSave.Filter := 'MP4|*.mp4|MKV|*.mkv|FLAC|*.flac';
    FDlgSave.FileName := ExtractFileName(FVal('mux_out', 'mux_out.mp4'));
    if FDlgSave.Execute then begin SetF('mux_out', FDlgSave.FileName); Invalidate; end;
    Exit;
  end;
  if Copy(AId, 1, 7) = 'muxfmt_' then begin SetF('muxfmt', Copy(AId, 8, 5)); Invalidate; Exit; end;
  if Copy(AId, 1, 6) = 'muxac_' then begin SetF('muxac', Copy(AId, 7, 6)); Invalidate; Exit; end;
  if AId = 'mux_run' then begin RunMux; Exit; end;
  if AId = 'br_demux_in' then begin BrowseField('demux_in', False, '容器|*.mp4;*.mkv;*.flac;*.m4a|所有文件|*.*'); Exit; end;
  if AId = 'br_demux_v' then
  begin
    FDlgSave.Filter := '视频裸流|*.h264;*.h265|所有文件|*.*';
    FDlgSave.FileName := ExtractFileName(FVal('demux_v', 'out.h264'));
    if FDlgSave.Execute then begin SetF('demux_v', FDlgSave.FileName); Invalidate; end;
    Exit;
  end;
  if AId = 'br_demux_a' then
  begin
    FDlgSave.Filter := '音频裸流|*.aac;*.mp3;*.flac;*.opus|所有文件|*.*';
    FDlgSave.FileName := ExtractFileName(FVal('demux_a', 'out.aac'));
    if FDlgSave.Execute then begin SetF('demux_a', FDlgSave.FileName); Invalidate; end;
    Exit;
  end;
  if AId = 'demux_run' then begin RunDemux; Exit; end;
  { stream }
  if Copy(AId, 1, 10) = 'pushproto_' then begin SetF('pushproto', Copy(AId, 11, 5)); Invalidate; Exit; end;
  if Copy(AId, 1, 10) = 'pullproto_' then begin SetF('pullproto', Copy(AId, 11, 5)); Invalidate; Exit; end;
  if Copy(AId, 1, 9) = 'srvproto_' then begin SetF('srvproto', Copy(AId, 10, 5)); Invalidate; Exit; end;
  if AId = 'pushrt' then begin SetF('pushrt', IfV(FBool('pushrt', True), '0', '1')); Invalidate; Exit; end;
  if AId = 'pullauto' then begin SetF('pullauto', IfV(FBool('pullauto', True), '0', '1')); Invalidate; Exit; end;
  if AId = 'br_push_in' then begin BrowseField('push_in', False, '媒体文件|*.mp4;*.mkv;*.flac|所有文件|*.*'); Exit; end;
  if AId = 'br_pull_out' then
  begin
    FDlgSave.Filter := 'MKV 录制|*.mkv|MP4 录制|*.mp4';
    FDlgSave.FileName := ExtractFileName(FVal('pull_out', 'capture.mkv'));
    if FDlgSave.Execute then begin SetF('pull_out', FDlgSave.FileName); Invalidate; end;
    Exit;
  end;
  if AId = 'pulldur-' then begin SetF('pulldur', IntToStr(Max(1, FInt('pulldur', 8) - 1))); Invalidate; Exit; end;
  if AId = 'pulldur+' then begin SetF('pulldur', IntToStr(Min(3600, FInt('pulldur', 8) + 1))); Invalidate; Exit; end;
  if AId = 'push_start' then begin StartPush; Exit; end;
  if AId = 'push_stop' then begin CancelTask; Exit; end;
  if AId = 'pull_start' then begin StartPull; Exit; end;
  if AId = 'pull_stop' then begin CancelTask; Exit; end;
  if AId = 'srv_toggle' then begin ToggleStreamServer; Exit; end;
  if AId = 'task_cancel' then begin CancelTask; Exit; end;
  if AId = 'mcp_toggle' then begin ToggleMcp; Exit; end;
  if AId = 'mcp_copy' then
  begin
    Clipboard.AsText := MpcEndpoint + #13#10 + 'Authorization: Bearer ' + FVal('mcp_token', '');
    Toast('已复制 MCP 端点与鉴权信息');
    Exit;
  end;
  i := 0;
end;

procedure TMediaShell.StartVideoTranscode;
var
  inp, outp, fmt: string;
  params: TStudioTaskParams;
begin
  if FTask <> nil then begin Toast('已有任务正在运行'); Exit; end;
  inp := FVal('vin', '');
  if (inp = '') or (not FileExists(inp)) then
  begin
    Toast('请先选择存在的输入视频文件');
    Exit;
  end;
  fmt := FVal('vfmt', 'mp4');
  outp := FVal('vout', '');
  if outp = '' then
  begin
    outp := ChangeFileExt(inp, '_out.' + fmt);
    SetF('vout', outp);
  end;
  if LowerCase(ExtractFileExt(outp)) <> '.' + fmt then
    outp := ChangeFileExt(outp, '.' + fmt);
  params := MakeVideoTask(inp, outp, fmt, FVal('vvc', 'h264'),
    FVal('vac', 'aac'), FInt('vq', 24), FInt('vbr', 128));
  FTask := TStudioTaskThread.Create(params, nil, nil);
  FTaskKind := tskVideoTranscode;
  FTaskQueueIdx := -1;
  FTaskStartedAt := TickNow;
  FTask.Start;
  FLastResultKind := 'video';
  AddLog(FLogs, '开始视频转码：' + ExtractFileName(inp) + ' → ' + ExtractFileName(outp));
  Toast('开始视频转码：' + ExtractFileName(inp));
  Invalidate;
end;

procedure TMediaShell.AddAudioQueue;
var
  inp, outp, codec, cont, ext: string;
  n: Integer;
  item: TQueueItem;
begin
  inp := FVal('ain', '');
  if (inp = '') or (not FileExists(inp)) then
  begin
    Toast('请先选择存在的输入文件');
    Exit;
  end;
  codec := FVal('acodec', 'mp3');
  case codec of
    'flac': cont := 'flac';
    'opus': cont := 'mkv';
  else cont := 'mp4';
  end;
  outp := FVal('aout', '');
  if outp = '' then
  begin
    if cont = 'flac' then ext := '.flac'
    else if cont = 'mkv' then ext := '.mkv'
    else ext := '.mp4';
    outp := ChangeFileExt(inp, '_out' + ext);
  end;
  FillChar(item, SizeOf(item), 0);
  item.InputFile := inp;
  item.OutputFile := outp;
  item.Codec := codec;
  item.Container := cont;
  item.SampleRate := FInt('arate', 44100);
  item.Channels := FInt('ach', 2);
  item.Bitrate := FInt('abr', 192);
  item.Status := qsPending;
  item.Summary := '等待';
  n := Length(FQueue);
  SetLength(FQueue, n + 1);
  FQueue[n] := item;
  SetF('aout', '');
  SetF('ain', '');
  Toast('已加入队列：' + ExtractFileName(inp));
  Invalidate;
end;

procedure TMediaShell.StartAudioBatch;
var
  i, cnt: Integer;
begin
  if FTask <> nil then begin Toast('已有任务正在运行'); Exit; end;
  cnt := 0;
  for i := 0 to High(FQueue) do
  begin
    if FQueue[i].Status in [qsPending, qsRunning] then
    begin
      if FQueue[i].Status = qsRunning then FQueue[i].Status := qsPending;
      Inc(cnt);
    end;
  end;
  if cnt = 0 then
  begin
    Toast('队列里没有等待的任务');
    Exit;
  end;
  FBatchRunning := True;
  StartNextAudio;
  Toast(Format('开始批量队列（%d 项）', [cnt]));
end;

procedure TMediaShell.StartNextAudio;
var
  i: Integer;
  params: TStudioTaskParams;
begin
  if FTask <> nil then Exit;
  i := -1;
  for i := 0 to High(FQueue) do
    if FQueue[i].Status = qsPending then
      Break;
  if (i < 0) or (i > High(FQueue)) or (FQueue[i].Status <> qsPending) then
  begin
    FBatchRunning := False;
    Invalidate;
    Exit;
  end;
  FQueue[i].Status := qsRunning;
  FQueue[i].Summary := '转码中';
  params := MakeAudioTask(FQueue[i].InputFile, FQueue[i].OutputFile,
    FQueue[i].Codec, FQueue[i].Container, 0, FQueue[i].Bitrate);
  params.SampleRate := FQueue[i].SampleRate;
  params.Channels := FQueue[i].Channels;
  FTask := TStudioTaskThread.Create(params, nil, nil);
  FTaskKind := tskAudioTranscode;
  FTaskQueueIdx := i;
  FTaskStartedAt := TickNow;
  FTask.Start;
  FLastResultKind := 'audio';
  AddLog(FLogs, Format('队列 #%d 开始：%s', [i + 1, ExtractFileName(FQueue[i].InputFile)]));
  Invalidate;
end;

procedure TMediaShell.CancelTask;
begin
  if FTask = nil then
  begin
    Toast('没有运行中的任务');
    Exit;
  end;
  FTask.RequestCancel;
  Toast('正在取消任务…');
  Invalidate;
end;

procedure TMediaShell.RunMux;
var
  outp, v, a: string;
  r: TStudioOutcome;
  fps: Integer;
begin
  if FTask <> nil then begin Toast('请等待当前任务结束'); Exit; end;
  v := FVal('mux_v', ''); a := FVal('mux_a', ''); outp := FVal('mux_out', '');
  if (v = '') and (a = '') then begin Toast('视频裸流与音频裸流至少填写一项'); Exit; end;
  if outp = '' then begin Toast('请填写输出容器文件'); Exit; end;
  fps := Max(1, FInt('muxfps', 30));
  OpMuxRaw(v, a, outp, FVal('muxfmt', 'mp4'), fps, 1, FVal('muxac', 'auto'), r);
  FLastOK := r.Ok; FLastResultKind := 'mux'; FLastSummary := r.Summary;
  FLastDetail := r.Detail; FLastOutput := r.OutputFile; FLastBytes := r.OutputBytes;
  AddLog(FMuxLogs, r.Summary);
  if r.Detail <> '' then AddLog(FMuxLogs, StringReplace(r.Detail, sLineBreak, ' / ', [rfReplaceAll]));
  Toast(r.Summary);
  Invalidate;
end;

procedure TMediaShell.RunDemux;
var
  inp, vout, aout: string;
  r: TStudioOutcome;
begin
  if FTask <> nil then begin Toast('请等待当前任务结束'); Exit; end;
  inp := FVal('demux_in', ''); vout := FVal('demux_v', ''); aout := FVal('demux_a', '');
  if (inp = '') or (not FileExists(inp)) then begin Toast('请选择存在的输入容器文件'); Exit; end;
  if (vout = '') and (aout = '') then begin Toast('视频裸流输出与音频裸流输出至少填写一项'); Exit; end;
  OpDemux(inp, vout, aout, r);
  FLastOK := r.Ok; FLastResultKind := 'demux'; FLastSummary := r.Summary;
  FLastDetail := r.Detail; FLastOutput := r.OutputFile; FLastBytes := r.OutputBytes;
  AddLog(FMuxLogs, r.Summary);
  if r.Detail <> '' then AddLog(FMuxLogs, StringReplace(r.Detail, sLineBreak, ' / ', [rfReplaceAll]));
  Toast(r.Summary);
  Invalidate;
end;

procedure TMediaShell.StartPush;
var
  inp, url, proto: string;
  params: TStudioTaskParams;
begin
  if FTask <> nil then begin Toast('已有任务正在运行'); Exit; end;
  inp := FVal('push_in', ''); url := Trim(FVal('push_url', ''));
  if (inp = '') or (not FileExists(inp)) then begin Toast('请选择存在的输入媒体文件'); Exit; end;
  if url = '' then begin Toast('请填写推流服务器 URL'); Exit; end;
  proto := FVal('pushproto', 'rtmp');
  params := MakePushTask(proto, url, inp, FBool('pushrt', True), 15000);
  FTask := TStudioTaskThread.Create(params, nil, nil);
  FTaskKind := tskStreamPush;
  FTaskQueueIdx := -1;
  FTaskStartedAt := TickNow;
  FTask.Start;
  FLastResultKind := 'push';
  AddLog(FStreamLog, '开始推流：' + url + ' ← ' + ExtractFileName(inp));
  Toast('开始推流：' + url);
  Invalidate;
end;

procedure TMediaShell.StartPull;
var
  url, outp, proto: string;
  params: TStudioTaskParams;
begin
  if FTask <> nil then begin Toast('已有任务正在运行'); Exit; end;
  url := Trim(FVal('pull_url', '')); outp := Trim(FVal('pull_out', ''));
  if url = '' then begin Toast('请填写拉流地址'); Exit; end;
  if outp = '' then
  begin
    outp := IncludeTrailingPathDelimiter(GetTempDir) + 'zms_capture.mkv';
    SetF('pull_out', outp);
  end;
  proto := FVal('pullproto', 'rtmp');
  params := MakePullTask(proto, url, outp, Max(1, FInt('pulldur', 8)), 5000);
  FTask := TStudioTaskThread.Create(params, nil, nil);
  FTaskKind := tskStreamPull;
  FTaskQueueIdx := -1;
  FTaskStartedAt := TickNow;
  FTask.Start;
  FLastResultKind := 'pull';
  AddLog(FStreamLog, '开始拉流：' + url + ' → ' + ExtractFileName(outp));
  Toast('开始拉流：' + url);
  Invalidate;
end;

procedure TMediaShell.ToggleStreamServer;
var
  proto: string;
  host, err: string;
  port: Integer;
  ok: Boolean;
begin
  if SharedStreamServer.Active then
  begin
    SharedStreamServer.Stop;
    AddLog(FStreamLog, '中继服务已停止');
    Toast('中继服务已停止');
    Invalidate;
    Exit;
  end;
  proto := FVal('srvproto', 'rtmp');
  host := Trim(FVal('srvhost', '127.0.0.1'));
  if host = '' then host := '127.0.0.1';
  port := FInt('srvport', 1935);
  if proto = 'rtsp' then
  begin
    ok := SharedStreamServer.Start(sspRtsp, host, port, err);
  end
  else
    ok := SharedStreamServer.Start(sspRtmp, host, port, err);
  if ok then
  begin
    AddLog(FStreamLog, '中继服务已启动：' + StreamProtocolName(SharedStreamServer.Protocol) + ' ' + host + ':' + IntToStr(SharedStreamServer.Port));
    Toast(Format('%s 中继已启动 · %s:%d', [UpperCase(proto), host, SharedStreamServer.Port]));
  end
  else
  begin
    AddLog(FStreamLog, '中继启动失败：' + err);
    Toast('中继启动失败：' + err);
  end;
  Invalidate;
end;

function TMediaShell.MpcEndpoint: string;
begin
  Result := 'http://' + FVal('mcp_host', '127.0.0.1') + ':' +
    IntToStr(FInt('mcp_port', 19931)) + '/mcp';
end;

procedure TMediaShell.PollMcpLogs;
var
  tmp: TStringList;
  i: Integer;
begin
  if FMCPCore = nil then Exit;
  if TickNow - FLastLogPoll < 450 then Exit;
  FLastLogPoll := TickNow;
  tmp := TStringList.Create;
  try
    FMCPCore.DrainLog(tmp);
    for i := 0 to tmp.Count - 1 do
    begin
      if (tmp[i] <> '') and
         (((tmp[i][1] = '[')) or
          ((Length(tmp[i]) >= 8) and (tmp[i][3] = ':') and (tmp[i][6] = ':'))) then
        AddLogRaw(FMcpLogs, tmp[i], 100)
      else
        AddLog(FMcpLogs, tmp[i], 100);
    end;
  finally
    tmp.Free;
  end;
end;

procedure TMediaShell.ToggleMcp;
var
  host, token, err: string;
  port: Integer;
begin
  if (FMCPHttp <> nil) and FMCPHttp.Started then
  begin
    FMCPHttp.Stop;
    FMCPHttp.Free;
    FMCPHttp := nil;
    FMCPCore.Free;
    FMCPCore := nil;
    AddLog(FMcpLogs, 'MCP HTTP 服务已停止');
    Toast('MCP 服务已停止');
    Invalidate;
    Exit;
  end;
  host := Trim(FVal('mcp_host', '127.0.0.1'));
  if host = '' then host := '127.0.0.1';
  port := FInt('mcp_port', 19931);
  token := Trim(FVal('mcp_token', ''));
  if token = '' then
  begin
    token := 'zms-local-' + LowerCase(IntToHex(Random(MaxInt), 8));
    SetF('mcp_token', token);
  end;
  if FMCPHttp = nil then
  begin
    FMCPCore := TStudioMcpCore.Create;
    FMCPHttp := TStudioMcpHttpServer.Create(FMCPCore, host, port, token, '/mcp');
  end;
  if FMCPHttp.Start then
  begin
    AddLog(FMcpLogs, 'MCP HTTP 服务已启动：' + FMCPHttp.Url);
    Toast(Format('MCP 已启动 · %s:%d', [host, port]));
  end
  else
  begin
    err := FMCPHttp.LastError;
    AddLog(FMcpLogs, 'MCP 启动失败：' + err);
    Toast('MCP 启动失败：' + err);
  end;
  Invalidate;
end;

procedure TMediaShell.Tick;
var
  out: TStudioOutcome;
  prevPct: Integer;
  wasPlaying, needPaint: Boolean;
  st: TStudioPlaybackState;
begin
  needPaint := False;
  { toast expiry }
  if (FToast <> '') and (TickNow >= FToastUntil) then
  begin
    FToast := '';
    needPaint := True;
  end;
  { playback update }
  st := SharedPlayback.Snapshot;
  wasPlaying := st.State in [cpsPlaying, cpsPaused, cpsEnded];
  if st.State = cpsPlaying then
  begin
    SharedPlayback.Update;
    needPaint := True;
  end;
  { task polling }
  if FTask <> nil then
  begin
    if FTask.Done then
    begin
      out := FTask.Outcome;
      FLastOK := out.Ok;
      FLastSummary := out.Summary;
      FLastDetail := out.Detail;
      FLastOutput := out.OutputFile;
      FLastBytes := out.OutputBytes;
      case FTaskKind of
        tskVideoTranscode:
          begin
            AddLog(FLogs, out.Summary);
            if out.Detail <> '' then AddLog(FLogs, StringReplace(out.Detail, sLineBreak, ' / ', [rfReplaceAll]));
          end;
        tskAudioTranscode:
          begin
            ApplyQueueResult(FTaskQueueIdx, out);
            AddLog(FLogs, out.Summary);
          end;
        tskStreamPush, tskStreamPull:
          begin
            AddLog(FStreamLog, out.Summary);
            if out.Detail <> '' then AddLog(FStreamLog, StringReplace(out.Detail, sLineBreak, ' / ', [rfReplaceAll]));
          end;
      end;
      FTask.Free;
      FTask := nil;
      if FTaskKind = tskAudioTranscode then
      begin
        if FBatchRunning then
          StartNextAudio
        else
        begin
          FBatchRunning := False;
        end;
      end
      else if (FTaskKind = tskStreamPull) and out.Ok and FBool('pullauto', True) and (out.OutputFile <> '') then
        OpenMedia(out.OutputFile, False);
      if out.Ok then
        Toast(out.Summary)
      else
        Toast(out.Summary);
      needPaint := True;
    end
    else
    begin
      prevPct := FTask.LastPercent;
      if prevPct >= 0 then needPaint := True;
    end;
  end;
  if FMCPCore <> nil then
  begin
    PollMcpLogs;
    if (FMCPHttp <> nil) and FMCPHttp.Started then
      needPaint := True;
  end;
  if SharedStreamServer.Active then
    needPaint := True;
  { prepare demo snapshot state machine }
  if FShotDemo <> '' then
  begin
    if (FShotDemoAt = 0) then
    begin
      FShotDemoAt := TickNow;
      PrepareDemo(FShotDemo);
      FShotHold := TickNow;
      needPaint := True;
    end
    else if not WorkIdle then
      FShotHold := TickNow;
  end;
  if needPaint then
    Invalidate;
end;

function TMediaShell.WorkIdle: Boolean;
begin
  Result := (FTask = nil) and (not FBatchRunning);
end;

procedure TMediaShell.PrepareDemo(const AKind: string);
var
  demo, outPath: string;
  i: Integer;
begin
  FShotDemo := '';
  demo := IncludeTrailingPathDelimiter(GetTempDir) + 'zms_demo_v2.mp4';
  if (AKind = 'player') or (AKind = 'video') or (AKind = 'mux') then
  begin
    if not FileExists(demo) then
      GenDemoAndOpen('field');
  end;
  if AKind = 'player' then
  begin
    SetActivePage(spPlayer);
    if FileExists(demo) then
      OpenMedia(demo, True)
    else
      GenDemoAndOpen('play');
  end
  else if AKind = 'video' then
  begin
    FPage := spConvert; FConvTab := 0;
    SetF('vin', demo);
    outPath := ChangeFileExt(demo, '_out.mp4');
    SetF('vout', outPath);
    SetF('vfmt', 'mp4'); SetF('vvc', 'h264'); SetF('vac', 'aac');
    StartVideoTranscode;
  end
  else if AKind = 'audio' then
  begin
    FPage := spConvert; FConvTab := 1;
    SetF('ain', demo); SetF('aout', ChangeFileExt(demo, '_q1.mp3')); SetF('acodec', 'mp3');
    AddAudioQueue;
    SetF('ain', demo); SetF('aout', ChangeFileExt(demo, '_q2.flac')); SetF('acodec', 'flac');
    AddAudioQueue;
    SetF('ain', demo); SetF('aout', ChangeFileExt(demo, '_q3.mkv')); SetF('acodec', 'opus');
    AddAudioQueue;
    StartAudioBatch;
  end
  else if AKind = 'mux' then
  begin
    FPage := spConvert; FConvTab := 2;
    SetF('demux_in', demo);
    SetF('demux_v', ChangeFileExt(demo, '.h264'));
    SetF('demux_a', ChangeFileExt(demo, '.aac'));
    RunDemux;
  end
  else if AKind = 'stream' then
  begin
    FPage := spStream; FStreamTab := 2;
    SetF('srvproto', 'rtmp'); SetF('srvhost', '127.0.0.1'); SetF('srvport', '19355');
    ToggleStreamServer;
    FStreamTab := 0;
    SetF('pushproto', 'rtmp'); SetF('push_in', demo);
    SetF('push_url', 'rtmp://127.0.0.1:19355/live/demo'); SetF('pushrt', '1');
    SetF('pullproto', 'rtmp'); SetF('pull_url', 'rtmp://127.0.0.1:19355/live/demo');
    SetF('pull_out', ChangeFileExt(demo, '_capture.mkv')); SetF('pulldur', '3');
    StartPush;
    for i := 1 to 10 do
      if (FTask = nil) or FTask.Done then Break else Sleep(40);
  end
  else if AKind = 'streamserver' then
  begin
    FPage := spStream; FStreamTab := 2;
    SetF('srvproto', 'rtmp'); SetF('srvhost', '127.0.0.1'); SetF('srvport', '19356');
    ToggleStreamServer;
  end
  else if AKind = 'mcp' then
  begin
    FPage := spMcp;
    SetF('mcp_host', '127.0.0.1'); SetF('mcp_port', '19931');
    ToggleMcp;
  end
  else if AKind = 'about' then
    FPage := spAbout
  else
    FPage := spOverview;
  Invalidate;
end;

function TMediaShell.UiSmokeReport: string;
var
  L: TStringList;
  i: Integer;
begin
  L := TStringList.Create;
  try
    L.Add('Z-MediaStudio UI smoke report');
    L.Add(Format('version=%s page=%d theme=%s', [StudioBuildInfo, Ord(FPage), IfV(FTheme.Dark, 'dark', 'light')]));
    for i := 0 to 6 do
    begin
      SetActivePage(TShellPage(i));
      Paint(FWidth, FHeight, 0);
      L.Add(Format('page%d hits=%d', [i, Length(FHits)]));
    end;
    L.Add(Format('mcp_tools=%d', [MCP_TOOL_COUNT]));
    L.Add(Format('mcp_running=%s', [BoolToStr((FMCPHttp <> nil) and FMCPHttp.Started, 'true', 'false')]));
    L.Add(Format('stream_running=%s', [BoolToStr(SharedStreamServer.Active, 'true', 'false')]));
    L.Add(Format('work_idle=%s', [BoolToStr(WorkIdle, 'true', 'false')]));
    L.Add(Format('queue_items=%d', [Length(FQueue)]));
    Result := L.Text;
  finally
    L.Free;
  end;
end;

procedure TMediaShell.SaveScreenshot(const AFileName: string);
var
  dir: string;
begin
  dir := ExtractFileDir(AFileName);
  if (dir <> '') and not DirectoryExists(dir) then
    ForceDirectories(dir);
  FSurface.SaveToPng(AFileName);
end;

end.
