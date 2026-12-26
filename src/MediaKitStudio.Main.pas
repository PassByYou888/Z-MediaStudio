{ Z-MediaStudio main window: standard LCL controls declared in
  MediaKitStudio.Main.lfm, themed by MediaKitStudio.Theme. All media work is
  delegated to MediaKitStudio.Core; the MCP server lives in
  MediaKitStudio.Mcp. }

unit MediaKitStudio.Main;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  ComCtrls, Grids, Menus, LCLType, LCLIntf, Math,
  MediaKitStudio.Theme, MediaKitStudio.Core, MediaKitStudio.Batch, MediaKitStudio.Mcp,
  MediaKitStudio.Cli, MediaKitStudio.About
  {$IFDEF MSWINDOWS}, Windows{$ENDIF};

type
  TMediaKitStudioMainForm = class(TForm)
    MainMenu: TMainMenu;
    MenuFile: TMenuItem;
    MiOpenMedia: TMenuItem;
    MiGenDemo: TMenuItem;
    MiSep1: TMenuItem;
    MiExit: TMenuItem;
    MenuView: TMenuItem;
    MiToggleTheme: TMenuItem;
    MenuHelp: TMenuItem;
    MiAbout: TMenuItem;
    PanelHeader: TPanel;
    LblBrand: TLabel;
    LblBrandSub: TLabel;
    BtnToggleTheme: TButton;
    BtnAbout: TButton;
    StatusBar: TStatusBar;
    PanelBody: TPanel;
    PageMain: TPageControl;
    TabProbe: TTabSheet;
    PanelProbeTop: TPanel;
    LblProbePath: TLabel;
    EditProbePath: TEdit;
    BtnBrowseProbe: TButton;
    BtnProbeDemo: TButton;
    BtnProbeRun: TButton;
    GridProbeTracks: TStringGrid;
    PanelProbeMemo: TPanel;
    LblProbeResultTitle: TLabel;
    MemoProbeResult: TMemo;
    TabConvert: TTabSheet;
    GroupMux: TGroupBox;
    LblMuxVideo: TLabel;
    EditMuxVideo: TEdit;
    BtnBrowseMuxVideo: TButton;
    BtnMuxRun: TButton;
    LblMuxAudio: TLabel;
    EditMuxAudio: TEdit;
    BtnBrowseMuxAudio: TButton;
    LblMuxOut: TLabel;
    EditMuxOut: TEdit;
    BtnBrowseMuxOut: TButton;
    LblMuxFormat: TLabel;
    ComboMuxFormat: TComboBox;
    LblMuxAudioCodec: TLabel;
    ComboMuxAudioCodec: TComboBox;
    LblMuxFps: TLabel;
    EditMuxFps: TEdit;
    LblMuxHint: TLabel;
    GroupDemux: TGroupBox;
    LblDemuxIn: TLabel;
    EditDemuxIn: TEdit;
    BtnBrowseDemuxIn: TButton;
    LblDemuxVOut: TLabel;
    EditDemuxVOut: TEdit;
    BtnBrowseDemuxVOut: TButton;
    LblDemuxAOut: TLabel;
    EditDemuxAOut: TEdit;
    BtnBrowseDemuxAOut: TButton;
    BtnDemuxRun: TButton;
    PanelConvertLog: TPanel;
    LblConvertLogTitle: TLabel;
    MemoConvertLog: TMemo;
    TabAudio: TTabSheet;
    PanelAudioTop: TPanel;
    LblAudioIn: TLabel;
    EditAudioIn: TEdit;
    BtnBrowseAudioIn: TButton;
    BtnTranscodeRun: TButton;
    LblAudioOut: TLabel;
    EditAudioOut: TEdit;
    BtnBrowseAudioOut: TButton;
    LblAudioCodec: TLabel;
    ComboAudioCodec: TComboBox;
    LblAudioContainer: TLabel;
    ComboAudioContainer: TComboBox;
    LblAudioRate: TLabel;
    ComboAudioRate: TComboBox;
    LblAudioChannels: TLabel;
    ComboAudioChannels: TComboBox;
    LblAudioBitrate: TLabel;
    ComboAudioBitrate: TComboBox;
    LblAudioHint: TLabel;
    PanelAudioLog: TPanel;
    LblAudioLogTitle: TLabel;
    MemoAudioLog: TMemo;
    PanelAudioQueue: TPanel;
    GroupAudioQueue: TGroupBox;
    BtnAudioAddQueue: TButton;
    BtnAudioBatchAdd: TButton;
    BtnBatchStart: TButton;
    BtnBatchCancel: TButton;
    BtnBatchClear: TButton;
    LblQueueStatus: TLabel;
    QueueProgress: TProgressBar;
    GridQueue: TStringGrid;
    TabMcp: TTabSheet;
    PanelMcpTop: TPanel;
    LblMcpHost: TLabel;
    EditMcpHost: TEdit;
    LblMcpPort: TLabel;
    EditMcpPort: TEdit;
    LblMcpToken: TLabel;
    EditMcpToken: TEdit;
    BtnMcpToggle: TButton;
    LblMcpState: TLabel;
    LblMcpEndpoint: TLabel;
    LblMcpHubHint: TLabel;
    PanelMcpBody: TPanel;
    PanelMcpTools: TPanel;
    LblMcpToolsTitle: TLabel;
    GridMcpTools: TStringGrid;
    PanelMcpLog: TPanel;
    LblMcpLogTitle: TLabel;
    MemoMcpLog: TMemo;
    OpenDialogAny: TOpenDialog;
    SaveDialogAny: TSaveDialog;
    TimerShot: TTimer;
    TimerPoll: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormDestroy(Sender: TObject);
    procedure BtnToggleThemeClick(Sender: TObject);
    procedure BtnAboutClick(Sender: TObject);
    procedure MiToggleThemeClick(Sender: TObject);
    procedure MiAboutClick(Sender: TObject);
    procedure MiOpenMediaClick(Sender: TObject);
    procedure MiExitClick(Sender: TObject);
    procedure BtnBrowseProbeClick(Sender: TObject);
    procedure BtnProbeRunClick(Sender: TObject);
    procedure BtnProbeDemoClick(Sender: TObject);
    procedure BtnBrowseMuxVideoClick(Sender: TObject);
    procedure BtnBrowseMuxAudioClick(Sender: TObject);
    procedure BtnBrowseMuxOutClick(Sender: TObject);
    procedure BtnMuxRunClick(Sender: TObject);
    procedure BtnBrowseDemuxInClick(Sender: TObject);
    procedure BtnBrowseDemuxVOutClick(Sender: TObject);
    procedure BtnBrowseDemuxAOutClick(Sender: TObject);
    procedure BtnDemuxRunClick(Sender: TObject);
    procedure BtnBrowseAudioInClick(Sender: TObject);
    procedure BtnBrowseAudioOutClick(Sender: TObject);
    procedure BtnTranscodeRunClick(Sender: TObject);
    procedure BtnAudioAddQueueClick(Sender: TObject);
    procedure BtnAudioBatchAddClick(Sender: TObject);
    procedure BtnBatchStartClick(Sender: TObject);
    procedure BtnBatchCancelClick(Sender: TObject);
    procedure BtnBatchClearClick(Sender: TObject);
    procedure BtnMcpToggleClick(Sender: TObject);
    procedure PageMainChange(Sender: TObject);
    procedure TimerShotTimer(Sender: TObject);
    procedure TimerPollTimer(Sender: TObject);
  private
    FLight: Boolean;
    FMcpCore: TStudioMcpCore;
    FMcpServer: TStudioMcpHttpServer;
    FQueue: TBatchJobArray;
    FBatchThread: TBatchTranscodeThread;
    FBatchRunning: Boolean;
    FShotPath: string;
    FShotTab: Integer;
    FUiSmokePath: string;
    FAboutShotPath: string;
    FShotDone: Boolean;
    FLastDir: string;
    FAboutForm: TMediaKitStudioAboutForm;
    procedure ApplyTheme;
    procedure StyleGroups;
    procedure StyleEdits;
    procedure StyleCombos;
    procedure StyleMemos;
    procedure InitGrids;
    procedure InitMcpPanel;
    procedure AppendLog(AMemo: TMemo; const AText: string);
    procedure SetStatus(const AText: string);
    procedure SelectTab(AIndex: Integer);
    procedure RunProbeInternal;
    procedure RunDemuxInternal;
    procedure RunMuxInternal;
    procedure RunTranscodeInternal;
    procedure BatchNotify(Kind: TBatchNotifyKind; AIndex: Integer; AOk: Boolean; const AMsg: string);
    procedure CurrentAudioOptions(out ACodec, AContainer: string; out ARate, AChannels, ABitrate: Integer);
    function AppendQueueJob(const AIn, AOut: string): Boolean;
    procedure RefreshQueueUI;
    procedure UpdateQueueStatus(const AText: string);
    procedure SetBatchButtons;
    procedure StartMcpServer;
    procedure StopMcpServer;
    procedure RefreshMcpState;
    procedure PrepareDemoData;
    procedure PrepareAboutShot;
    procedure DoShot;
    procedure DoUiSmoke;
    procedure CaptureControlClient(AControl: TWinControl; const APath: string);
    function PickOpenFile(const ATitle, AFilter: string; out AFile: string): Boolean;
    function PickSaveFile(const ATitle, ADefExt, AFilter: string; var AFile: string): Boolean;
    function DefaultAudioOutName(const AInFile: string): string;
  public
  end;

var
  ZMediaStudioMainForm: TMediaKitStudioMainForm;

implementation

{$R *.lfm}

const
  MCP_TOOL_ROWS: array[0..6, 0..1] of string = (
    ('mediakit_ping', '服务探活：引擎、版本、工具数'),
    ('mediakit_probe', '媒体探测：格式识别 + 容器轨道解析'),
    ('mediakit_format_center', '格式与能力矩阵（可 filter 过滤）'),
    ('mediakit_mux_raw', '裸流封装：H.264/H.265 + 音频 → MP4/MKV/FLAC'),
    ('mediakit_demux', '容器解封装：→ Annex-B 视频 + 音频裸流'),
    ('mediakit_transcode_audio', '音频转码：WAV/MP3/AAC/FLAC/Opus → MP3/AAC/FLAC/Opus'),
    ('mediakit_generate_demo', '生成演示样片：彩条 + 440Hz 正弦音直编')
  );

function JsonEscapeStr(const S: string): string;
var
  i: Integer;
  c: Char;
begin
  Result := '';
  for i := 1 to Length(S) do
  begin
    c := S[i];
    if c = '"' then
      Result := Result + '\"'
    else if c = '\' then
      Result := Result + '\\'
    else if c = #10 then
      Result := Result + '\n'
    else if c = #13 then
      Result := Result + '\r'
    else if c = #9 then
      Result := Result + '\t'
    else
      Result := Result + c;
  end;
end;

{ -------------------------------------------------------------------------- }
{ Lifecycle                                                                  }
{ -------------------------------------------------------------------------- }

procedure TMediaKitStudioMainForm.FormCreate(Sender: TObject);
begin
  FLight := ArgValue('--theme', 'light') <> 'dark';
  FShotPath := ArgValue('--demo-shot', '');
  FShotTab := StrToIntDef(ArgValue('--shot-tab', '0'), 0);
  FUiSmokePath := ArgValue('--ui-smoke', '');
  FAboutShotPath := ArgValue('--about-shot', '');
  FShotDone := False;
  FLastDir := IncludeTrailingPathDelimiter(GetTempDir);
  SetZTheme(FLight);
  InitGrids;
  InitMcpPanel;
  ApplyTheme;
  SetStatus('就绪 · ' + StudioBuildInfo);
  if (FShotPath <> '') or (FUiSmokePath <> '') or (FAboutShotPath <> '') then
  begin
    PrepareDemoData;
    if FAboutShotPath <> '' then
      PrepareAboutShot;
    TimerPoll.Enabled := True;
    TimerShot.Enabled := True;
  end;
end;

procedure TMediaKitStudioMainForm.FormShow(Sender: TObject);
begin
  if (FShotPath <> '') or (FUiSmokePath <> '') then
  begin
    {$IFDEF MSWINDOWS}
    SetWindowPos(Handle, HWND_TOP, 0, 0, Width, Height, SWP_NOSIZE or SWP_SHOWWINDOW);
    {$ENDIF}
  end;
end;

procedure TMediaKitStudioMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := True;
  if FBatchRunning and (FBatchThread <> nil) then
    FBatchThread.RequestCancel;
  StopMcpServer;
end;

procedure TMediaKitStudioMainForm.FormDestroy(Sender: TObject);
begin
  if FBatchThread <> nil then
  begin
    FBatchThread.RequestCancel;
    FBatchThread.WaitFor;
    FBatchThread.Free;
    FBatchThread := nil;
  end;
  StopMcpServer;
  if FMcpCore <> nil then
  begin
    FMcpCore.Free;
    FMcpCore := nil;
  end;
end;

{ -------------------------------------------------------------------------- }
{ Theme + grids                                                              }
{ -------------------------------------------------------------------------- }

procedure TMediaKitStudioMainForm.ApplyTheme;
begin
  Color := GZPalette.Bg;
  PanelHeader.Color := GZPalette.Header;
  PanelBody.Color := GZPalette.Bg;
  PanelProbeTop.Color := GZPalette.Bg;
  PanelProbeMemo.Color := GZPalette.Bg;
  PanelConvertLog.Color := GZPalette.Bg;
  PanelAudioTop.Color := GZPalette.Bg;
  PanelAudioLog.Color := GZPalette.Bg;
  PanelMcpTop.Color := GZPalette.Bg;
  PanelMcpBody.Color := GZPalette.Bg;
  PanelMcpTools.Color := GZPalette.Bg;
  PanelMcpLog.Color := GZPalette.Bg;
  PageMain.Color := GZPalette.Bg;
  TabProbe.Color := GZPalette.Bg;
  TabConvert.Color := GZPalette.Bg;
  TabAudio.Color := GZPalette.Bg;
  TabMcp.Color := GZPalette.Bg;

  SetLabelTone(LblBrand, GZPalette.Accent);
  SetLabelTone(LblBrandSub, GZPalette.Muted);
  SetLabelTone(LblProbePath, GZPalette.Text);
  SetLabelTone(LblProbeResultTitle, GZPalette.Text);
  SetLabelTone(LblMuxVideo, GZPalette.Text);
  SetLabelTone(LblMuxAudio, GZPalette.Text);
  SetLabelTone(LblMuxOut, GZPalette.Text);
  SetLabelTone(LblMuxFormat, GZPalette.Text);
  SetLabelTone(LblMuxAudioCodec, GZPalette.Text);
  SetLabelTone(LblMuxFps, GZPalette.Text);
  SetLabelTone(LblMuxHint, GZPalette.Muted);
  SetLabelTone(LblDemuxIn, GZPalette.Text);
  SetLabelTone(LblDemuxVOut, GZPalette.Text);
  SetLabelTone(LblDemuxAOut, GZPalette.Text);
  SetLabelTone(LblConvertLogTitle, GZPalette.Text);
  SetLabelTone(LblAudioIn, GZPalette.Text);
  SetLabelTone(LblAudioOut, GZPalette.Text);
  SetLabelTone(LblAudioCodec, GZPalette.Text);
  SetLabelTone(LblAudioContainer, GZPalette.Text);
  SetLabelTone(LblAudioRate, GZPalette.Text);
  SetLabelTone(LblAudioChannels, GZPalette.Text);
  SetLabelTone(LblAudioBitrate, GZPalette.Text);
  SetLabelTone(LblAudioHint, GZPalette.Muted);
  SetLabelTone(LblAudioLogTitle, GZPalette.Text);
  SetLabelTone(LblQueueStatus, GZPalette.Muted);
  SetLabelTone(LblMcpHost, GZPalette.Text);
  SetLabelTone(LblMcpPort, GZPalette.Text);
  SetLabelTone(LblMcpToken, GZPalette.Text);
  SetLabelTone(LblMcpState, GZPalette.Muted);
  SetLabelTone(LblMcpEndpoint, GZPalette.Text);
  SetLabelTone(LblMcpHubHint, GZPalette.Muted);
  SetLabelTone(LblMcpToolsTitle, GZPalette.Text);
  SetLabelTone(LblMcpLogTitle, GZPalette.Text);

  StyleGroups;
  StyleEdits;
  StyleCombos;
  StyleMemos;
  StyleStatusBar(StatusBar);
  StyleGrid(GridProbeTracks, 1);
  StyleGrid(GridMcpTools, 1);
  StyleGrid(GridQueue, 1);
  GridProbeTracks.FixedColor := GZPalette.SurfaceAlt;
  GridMcpTools.FixedColor := GZPalette.SurfaceAlt;
  GridQueue.FixedColor := GZPalette.SurfaceAlt;

  StyleGroup(GroupMux);
  StyleGroup(GroupDemux);
  StyleGroup(GroupAudioQueue);
  StylePanel(PanelHeader);
  StylePanel(PanelBody);
  StylePanel(PanelProbeTop);
  StylePanel(PanelProbeMemo);
  StylePanel(PanelConvertLog);
  StylePanel(PanelAudioTop);
  StylePanel(PanelAudioQueue);
  StylePanel(PanelAudioLog);
  StylePanel(PanelMcpTop);
  StylePanel(PanelMcpBody);
  StylePanel(PanelMcpTools);
  StylePanel(PanelMcpLog);
  PanelHeader.Color := GZPalette.Header;
  PanelBody.Color := GZPalette.Bg;

  if FLight then
    BtnToggleTheme.Caption := '深色模式'
  else
    BtnToggleTheme.Caption := '浅色模式';
  Invalidate;
end;

procedure TMediaKitStudioMainForm.StyleGroups;
begin
  // kept inline in ApplyTheme through Theme unit helpers
end;

procedure TMediaKitStudioMainForm.StyleEdits;
begin
  StyleEdit(EditProbePath);
  StyleEdit(EditMuxVideo);
  StyleEdit(EditMuxAudio);
  StyleEdit(EditMuxOut);
  StyleEdit(EditMuxFps);
  StyleEdit(EditDemuxIn);
  StyleEdit(EditDemuxVOut);
  StyleEdit(EditDemuxAOut);
  StyleEdit(EditAudioIn);
  StyleEdit(EditAudioOut);
  StyleEdit(EditMcpHost);
  StyleEdit(EditMcpPort);
  StyleEdit(EditMcpToken);
end;

procedure TMediaKitStudioMainForm.StyleCombos;
begin
  StyleCombo(ComboMuxFormat);
  StyleCombo(ComboMuxAudioCodec);
  StyleCombo(ComboAudioCodec);
  StyleCombo(ComboAudioContainer);
  StyleCombo(ComboAudioRate);
  StyleCombo(ComboAudioChannels);
  StyleCombo(ComboAudioBitrate);
end;

procedure TMediaKitStudioMainForm.StyleMemos;
begin
  StyleMemo(MemoProbeResult, GZPalette.Surface);
  StyleMemo(MemoConvertLog, GZPalette.Surface);
  StyleMemo(MemoAudioLog, GZPalette.Surface);
  StyleMemo(MemoMcpLog, GZPalette.Surface);
  MemoProbeResult.Font.Name := 'Consolas';
  MemoConvertLog.Font.Name := 'Consolas';
  MemoAudioLog.Font.Name := 'Consolas';
  MemoMcpLog.Font.Name := 'Consolas';
end;

procedure TMediaKitStudioMainForm.InitGrids;
var
  I: Integer;
begin
  GridProbeTracks.ColCount := 7;
  GridProbeTracks.RowCount := 2;
  GridProbeTracks.Cells[0, 0] := '轨道';
  GridProbeTracks.Cells[1, 0] := '编码';
  GridProbeTracks.Cells[2, 0] := '分辨率 / 采样率';
  GridProbeTracks.Cells[3, 0] := '样本数';
  GridProbeTracks.Cells[4, 0] := '时长';
  GridProbeTracks.Cells[5, 0] := '私有数据';
  GridProbeTracks.Cells[6, 0] := '关键帧';
  GridProbeTracks.ColWidths[0] := 72;
  GridProbeTracks.ColWidths[1] := 104;
  GridProbeTracks.ColWidths[2] := 168;
  GridProbeTracks.ColWidths[3] := 62;
  GridProbeTracks.ColWidths[4] := 72;
  GridProbeTracks.ColWidths[5] := 76;
  GridProbeTracks.ColWidths[6] := 56;
  GridProbeTracks.Cells[0, 1] := '（尚无探测结果）';

  GridMcpTools.ColCount := 2;
  GridMcpTools.RowCount := 1 + Length(MCP_TOOL_ROWS);
  GridMcpTools.Cells[0, 0] := '工具';
  GridMcpTools.Cells[1, 0] := '说明';
  GridMcpTools.ColWidths[0] := 172;
  GridMcpTools.ColWidths[1] := 432;
  for I := 0 to High(MCP_TOOL_ROWS) do
  begin
    GridMcpTools.Cells[0, I + 1] := MCP_TOOL_ROWS[I][0];
    GridMcpTools.Cells[1, I + 1] := MCP_TOOL_ROWS[I][1];
  end;

  GridQueue.ColCount := 5;
  GridQueue.RowCount := 2;
  GridQueue.FixedRows := 1;
  GridQueue.FixedCols := 1;
  GridQueue.Cells[0, 0] := '#';
  GridQueue.Cells[1, 0] := '输入文件';
  GridQueue.Cells[2, 0] := '输出文件';
  GridQueue.Cells[3, 0] := '状态';
  GridQueue.Cells[4, 0] := '结果 / 摘要';
  GridQueue.ColWidths[0] := 44;
  GridQueue.ColWidths[1] := 300;
  GridQueue.ColWidths[2] := 300;
  GridQueue.ColWidths[3] := 88;
  GridQueue.ColWidths[4] := 560;
  RefreshQueueUI;
end;

procedure TMediaKitStudioMainForm.InitMcpPanel;
begin
  LblMcpEndpoint.Caption := 'MCP 端点：http://' + Trim(EditMcpHost.Text) + ':' +
    Trim(EditMcpPort.Text) + '/mcp';
  LblMcpState.Caption := '状态：未启动';
end;

procedure TMediaKitStudioMainForm.AppendLog(AMemo: TMemo; const AText: string);
var
  s: string;
begin
  if AMemo = nil then
    Exit;
  s := '[' + FormatDateTime('hh:nn:ss', Now) + '] ' + AText;
  AMemo.Lines.Add(s);
  AMemo.Lines.Add('');
  AMemo.SelStart := Length(AMemo.Text);
  AMemo.SelLength := 0;
  SendMessage(AMemo.Handle, EM_SCROLLCARET, 0, 0);
end;

procedure TMediaKitStudioMainForm.SetStatus(const AText: string);
begin
  StatusBar.SimpleText := AText;
end;

procedure TMediaKitStudioMainForm.SelectTab(AIndex: Integer);
begin
  if (AIndex >= 0) and (AIndex < PageMain.PageCount) then
    PageMain.ActivePageIndex := AIndex;
end;

{ -------------------------------------------------------------------------- }
{ File pickers                                                               }
{ -------------------------------------------------------------------------- }

function TMediaKitStudioMainForm.PickOpenFile(const ATitle, AFilter: string;
  out AFile: string): Boolean;
begin
  Result := False;
  AFile := '';
  OpenDialogAny.Title := ATitle;
  if AFilter <> '' then
    OpenDialogAny.Filter := AFilter
  else
    OpenDialogAny.Filter := '所有文件 (*.*)|*.*';
  OpenDialogAny.InitialDir := FLastDir;
  if OpenDialogAny.Execute then
  begin
    AFile := OpenDialogAny.FileName;
    FLastDir := ExtractFileDir(AFile);
    Result := True;
  end;
end;

function TMediaKitStudioMainForm.PickSaveFile(const ATitle, ADefExt, AFilter: string;
  var AFile: string): Boolean;
begin
  Result := False;
  SaveDialogAny.Title := ATitle;
  SaveDialogAny.Filter := AFilter;
  SaveDialogAny.DefaultExt := ADefExt;
  SaveDialogAny.InitialDir := FLastDir;
  if (AFile <> '') and (ExtractFileDir(AFile) <> '') then
  begin
    SaveDialogAny.InitialDir := ExtractFileDir(AFile);
    SaveDialogAny.FileName := ExtractFileName(AFile);
  end;
  if SaveDialogAny.Execute then
  begin
    AFile := SaveDialogAny.FileName;
    FLastDir := ExtractFileDir(AFile);
    Result := True;
  end;
end;

{ -------------------------------------------------------------------------- }
{ Probe tab                                                                  }
{ -------------------------------------------------------------------------- }

procedure TMediaKitStudioMainForm.RunProbeInternal;
var
  res: TStudioOutcome;
  rows: TStringList;
  i, r: Integer;
  parts: TStringList;
begin
  OpProbe(Trim(EditProbePath.Text), res);
  MemoProbeResult.Lines.BeginUpdate;
  try
    MemoProbeResult.Lines.Clear;
    MemoProbeResult.Lines.Add(res.Summary);
    MemoProbeResult.Lines.Add('');
    MemoProbeResult.Lines.AddStrings(res.Detail);
  finally
    MemoProbeResult.Lines.EndUpdate;
  end;
  rows := TStringList.Create;
  parts := TStringList.Create;
  try
    rows.Clear;
    if res.Ok then
      CollectTracks(Trim(EditProbePath.Text), rows);
    GridProbeTracks.RowCount := 2;
    for i := 0 to GridProbeTracks.ColCount - 1 do
      GridProbeTracks.Cells[i, 1] := '';
    if rows.Count = 0 then
    begin
      GridProbeTracks.Cells[0, 1] := '（无容器轨道）';
    end
    else
    begin
      GridProbeTracks.RowCount := 1 + rows.Count;
      for i := 0 to rows.Count - 1 do
      begin
        parts.Clear;
        parts.Delimiter := '|';
        parts.StrictDelimiter := True;
        parts.QuoteChar := #0;
        parts.DelimitedText := rows[i];
        for r := 0 to GridProbeTracks.ColCount - 1 do
          if r < parts.Count then
            GridProbeTracks.Cells[r, i + 1] := parts[r]
          else
            GridProbeTracks.Cells[r, i + 1] := '';
      end;
    end;
  finally
    rows.Free;
    parts.Free;
  end;
  SetStatus(res.Summary);
end;

procedure TMediaKitStudioMainForm.BtnBrowseProbeClick(Sender: TObject);
var
  f: string;
begin
  if PickOpenFile('选择要探测的媒体文件',
    '媒体文件 (*.mp4;*.mkv;*.m4a;*.flac;*.mp3;*.aac;*.wav;*.opus;*.h264;*.h265)|*.mp4;*.mkv;*.m4a;*.flac;*.mp3;*.aac;*.wav;*.opus;*.h264;*.h265|所有文件 (*.*)|*.*',
    f) then
  begin
    EditProbePath.Text := f;
    RunProbeInternal;
  end;
end;

procedure TMediaKitStudioMainForm.BtnProbeRunClick(Sender: TObject);
begin
  if Trim(EditProbePath.Text) = '' then
  begin
    SetStatus('请先填写或浏览选择一个媒体文件');
    Exit;
  end;
  RunProbeInternal;
end;

procedure TMediaKitStudioMainForm.MiOpenMediaClick(Sender: TObject);
begin
  SelectTab(0);
  BtnBrowseProbeClick(Sender);
end;

procedure TMediaKitStudioMainForm.BtnProbeDemoClick(Sender: TObject);
var
  dir, demo: string;
  res: TStudioOutcome;
begin
  dir := IncludeTrailingPathDelimiter(GetTempDir) + 'Z-MediaStudio';
  ForceDirectories(dir);
  demo := dir + '\demo_' + FormatDateTime('hhnnss', Now) + '.mp4';
  Screen.Cursor := crHourGlass;
  try
    OpGenerateDemo(demo, 'mp4', 'h264', 'aac', 160, 120, 30, 30, 28, res);
  finally
    Screen.Cursor := crDefault;
  end;
  if res.Ok then
  begin
    EditProbePath.Text := demo;
    SelectTab(0);
    RunProbeInternal;
    SetStatus('演示样片已生成：' + demo + '（' + IntToStr(res.OutputBytes) + ' 字节）');
  end
  else
  begin
    SetStatus('演示样片生成失败：' + res.Summary);
    MessageDlg('生成演示样片失败：' + #10 + res.Summary, mtError, [mbOK], 0);
  end;
end;

{ -------------------------------------------------------------------------- }
{ Convert tab                                                                }
{ -------------------------------------------------------------------------- }

procedure TMediaKitStudioMainForm.BtnBrowseMuxVideoClick(Sender: TObject);
var
  f: string;
begin
  if PickOpenFile('选择 H.264 / H.265 Annex-B 视频裸流',
    '视频裸流 (*.h264;*.264;*.h265;*.265;*.hevc)|*.h264;*.264;*.h265;*.265;*.hevc|所有文件 (*.*)|*.*', f) then
    EditMuxVideo.Text := f;
end;

procedure TMediaKitStudioMainForm.BtnBrowseMuxAudioClick(Sender: TObject);
var
  f: string;
begin
  if PickOpenFile('选择音频裸流（MP3 / AAC ADTS / FLAC / Opus ZPK）',
    '音频裸流 (*.mp3;*.aac;*.adts;*.flac;*.opus;*.zpk)|*.mp3;*.aac;*.adts;*.flac;*.opus;*.zpk|所有文件 (*.*)|*.*', f) then
    EditMuxAudio.Text := f;
end;

procedure TMediaKitStudioMainForm.BtnBrowseMuxOutClick(Sender: TObject);
var
  f, ext: string;
begin
  if ComboMuxFormat.ItemIndex = 1 then
    ext := 'mkv'
  else
    ext := 'mp4';
  f := EditMuxOut.Text;
  if PickSaveFile('封装输出文件', ext, ext + ' 容器 (*.' + ext + ')|*.' + ext + '|所有文件 (*.*)|*.*', f) then
    EditMuxOut.Text := f;
end;

procedure TMediaKitStudioMainForm.RunMuxInternal;
var
  res: TStudioOutcome;
  fmtStr, fpsStr, acodecStr: string;
  p, fpsNum, fpsDen: Integer;
begin
  case ComboMuxFormat.ItemIndex of
    1: fmtStr := 'mkv';
  else
    fmtStr := 'mp4';
  end;
  case ComboMuxAudioCodec.ItemIndex of
    1: acodecStr := 'mp3';
    2: acodecStr := 'aac';
    3: acodecStr := 'flac';
    4: acodecStr := 'opus';
  else
    acodecStr := 'auto';
  end;
  fpsStr := Trim(EditMuxFps.Text);
  p := Pos('/', fpsStr);
  if p > 0 then
  begin
    fpsNum := StrToIntDef(Copy(fpsStr, 1, p - 1), 30);
    fpsDen := StrToIntDef(Copy(fpsStr, p + 1, MaxInt), 1);
  end
  else
  begin
    fpsNum := StrToIntDef(fpsStr, 30);
    fpsDen := 1;
  end;
  Screen.Cursor := crHourGlass;
  try
    OpMuxRaw(Trim(EditMuxVideo.Text), Trim(EditMuxAudio.Text), Trim(EditMuxOut.Text),
      fmtStr, fpsNum, fpsDen, acodecStr, res);
  finally
    Screen.Cursor := crDefault;
  end;
  AppendLog(MemoConvertLog, '[封装] ' + res.Summary + #10 + res.Detail);
  SetStatus(res.Summary);
end;

procedure TMediaKitStudioMainForm.BtnMuxRunClick(Sender: TObject);
begin
  if Trim(EditMuxOut.Text) = '' then
  begin
    SetStatus('请先填写封装输出文件路径');
    Exit;
  end;
  RunMuxInternal;
end;

procedure TMediaKitStudioMainForm.BtnBrowseDemuxInClick(Sender: TObject);
var
  f: string;
  base: string;
begin
  if PickOpenFile('选择要解封装的容器文件',
    '容器文件 (*.mp4;*.m4a;*.mkv;*.mka;*.flac)|*.mp4;*.m4a;*.mkv;*.mka;*.flac|所有文件 (*.*)|*.*', f) then
  begin
    EditDemuxIn.Text := f;
    base := ChangeFileExt(f, '');
    if Trim(EditDemuxVOut.Text) = '' then
      EditDemuxVOut.Text := base + '_video.h264';
    if Trim(EditDemuxAOut.Text) = '' then
      EditDemuxAOut.Text := base + '_audio.aac';
  end;
end;

procedure TMediaKitStudioMainForm.BtnBrowseDemuxVOutClick(Sender: TObject);
var
  f: string;
begin
  f := EditDemuxVOut.Text;
  if PickSaveFile('选择视频裸流输出路径', 'h264',
    '视频裸流 (*.h264;*.265)|*.h264;*.265|所有文件 (*.*)|*.*', f) then
    EditDemuxVOut.Text := f;
end;

procedure TMediaKitStudioMainForm.BtnBrowseDemuxAOutClick(Sender: TObject);
var
  f: string;
begin
  f := EditDemuxAOut.Text;
  if PickSaveFile('选择音频裸流输出路径', 'aac',
    '音频裸流 (*.aac;*.mp3;*.flac;*.opus;*.bin)|*.aac;*.mp3;*.flac;*.opus;*.bin|所有文件 (*.*)|*.*', f) then
    EditDemuxAOut.Text := f;
end;

procedure TMediaKitStudioMainForm.RunDemuxInternal;
var
  res: TStudioOutcome;
begin
  Screen.Cursor := crHourGlass;
  try
    OpDemux(Trim(EditDemuxIn.Text), Trim(EditDemuxVOut.Text), Trim(EditDemuxAOut.Text), res);
  finally
    Screen.Cursor := crDefault;
  end;
  AppendLog(MemoConvertLog, '[解封装] ' + res.Summary + #10 + res.Detail);
  SetStatus(res.Summary);
end;

procedure TMediaKitStudioMainForm.BtnDemuxRunClick(Sender: TObject);
begin
  if Trim(EditDemuxIn.Text) = '' then
  begin
    SetStatus('请先填写输入容器路径');
    Exit;
  end;
  if (Trim(EditDemuxVOut.Text) = '') and (Trim(EditDemuxAOut.Text) = '') then
  begin
    SetStatus('至少填写一个输出路径（视频裸流或音频裸流）');
    Exit;
  end;
  RunDemuxInternal;
end;

{ -------------------------------------------------------------------------- }
{ Audio tab                                                                  }
{ -------------------------------------------------------------------------- }

procedure TMediaKitStudioMainForm.BtnBrowseAudioInClick(Sender: TObject);
var
  f: string;
begin
  if PickOpenFile('选择输入音频文件',
    '音频/媒体 (*.wav;*.mp3;*.aac;*.adts;*.flac;*.opus;*.mp4;*.mkv;*.m4a)|*.wav;*.mp3;*.aac;*.adts;*.flac;*.opus;*.mp4;*.mkv;*.m4a|所有文件 (*.*)|*.*', f) then
  begin
    EditAudioIn.Text := f;
    if Trim(EditAudioOut.Text) = '' then
      EditAudioOut.Text := DefaultAudioOutName(f);
  end;
end;

function TMediaKitStudioMainForm.DefaultAudioOutName(const AInFile: string): string;
var
  ext: string;
begin
  case ComboAudioCodec.ItemIndex of
    2: ext := '.flac';
    3: ext := '.mkv';
  else
    ext := '.mp4';
  end;
  Result := ChangeFileExt(AInFile, ext);
end;

procedure TMediaKitStudioMainForm.BtnBrowseAudioOutClick(Sender: TObject);
var
  f, ext: string;
begin
  case ComboAudioCodec.ItemIndex of
    2: ext := 'flac';
    3: ext := 'mkv';
  else
    ext := 'mp4';
  end;
  f := EditAudioOut.Text;
  if (f = '') and (Trim(EditAudioIn.Text) <> '') then
    f := DefaultAudioOutName(Trim(EditAudioIn.Text));
  if PickSaveFile('选择转码输出文件', ext,
    ext + ' 输出 (*.' + ext + ')|*.' + ext + '|所有文件 (*.*)|*.*', f) then
    EditAudioOut.Text := f;
end;

procedure TMediaKitStudioMainForm.RunTranscodeInternal;
var
  res: TStudioOutcome;
  codecStr, containerStr: string;
  rate, ch, br: Integer;
begin
  case ComboAudioCodec.ItemIndex of
    1: codecStr := 'aac';
    2: codecStr := 'flac';
    3: codecStr := 'opus';
  else
    codecStr := 'mp3';
  end;
  case ComboAudioContainer.ItemIndex of
    1: containerStr := 'mp4';
    2: containerStr := 'mkv';
    3: containerStr := 'flac';
  else
    containerStr := 'auto';
  end;
  case ComboAudioRate.ItemIndex of
    1: rate := 44100;
    2: rate := 48000;
    3: rate := 22050;
  else
    rate := 0;
  end;
  case ComboAudioChannels.ItemIndex of
    1: ch := 1;
    2: ch := 2;
  else
    ch := 0;
  end;
  case ComboAudioBitrate.ItemIndex of
    1: br := 96;
    2: br := 128;
    3: br := 192;
    4: br := 256;
    5: br := 320;
  else
    br := 0;
  end;
  Screen.Cursor := crHourGlass;
  try
    OpTranscodeAudio(Trim(EditAudioIn.Text), Trim(EditAudioOut.Text), codecStr,
      containerStr, rate, ch, br, res);
  finally
    Screen.Cursor := crDefault;
  end;
  AppendLog(MemoAudioLog, res.Summary + #10 + res.Detail);
  SetStatus(res.Summary);
end;

procedure TMediaKitStudioMainForm.BtnTranscodeRunClick(Sender: TObject);
begin
  if Trim(EditAudioIn.Text) = '' then
  begin
    SetStatus('请先填写或浏览选择输入音频');
    Exit;
  end;
  if Trim(EditAudioOut.Text) = '' then
    EditAudioOut.Text := DefaultAudioOutName(Trim(EditAudioIn.Text));
  RunTranscodeInternal;
end;

{ -------------------------------------------------------------------------- }
{ Batch transcode queue (v1.1)                                               }
{ -------------------------------------------------------------------------- }

procedure TMediaKitStudioMainForm.CurrentAudioOptions(out ACodec, AContainer: string;
  out ARate, AChannels, ABitrate: Integer);
begin
  case ComboAudioCodec.ItemIndex of
    1: ACodec := 'aac';
    2: ACodec := 'flac';
    3: ACodec := 'opus';
  else
    ACodec := 'mp3';
  end;
  case ComboAudioContainer.ItemIndex of
    1: AContainer := 'mp4';
    2: AContainer := 'mkv';
    3: AContainer := 'flac';
  else
    AContainer := 'auto';
  end;
  case ComboAudioRate.ItemIndex of
    1: ARate := 44100;
    2: ARate := 48000;
    3: ARate := 22050;
  else
    ARate := 0;
  end;
  case ComboAudioChannels.ItemIndex of
    1: AChannels := 1;
    2: AChannels := 2;
  else
    AChannels := 0;
  end;
  case ComboAudioBitrate.ItemIndex of
    1: ABitrate := 96;
    2: ABitrate := 128;
    3: ABitrate := 192;
    4: ABitrate := 256;
    5: ABitrate := 320;
  else
    ABitrate := 0;
  end;
end;

procedure TMediaKitStudioMainForm.RefreshQueueUI;
var
  i, n, rows: Integer;
begin
  if GridQueue = nil then
    Exit;
  n := Length(FQueue);
  rows := n;
  if rows < 1 then
    rows := 1;
  GridQueue.RowCount := 1 + rows;
  if n = 0 then
  begin
    GridQueue.Cells[0, 1] := '';
    GridQueue.Cells[1, 1] := '（队列为空：填好输入/输出后点“加入队列”，或点“批量添加…”）';
    GridQueue.Cells[2, 1] := '';
    GridQueue.Cells[3, 1] := '';
    GridQueue.Cells[4, 1] := '';
  end
  else
    for i := 0 to n - 1 do
    begin
      GridQueue.Cells[0, i + 1] := IntToStr(i + 1);
      GridQueue.Cells[1, i + 1] := FQueue[i].InputFile;
      GridQueue.Cells[2, i + 1] := FQueue[i].OutputFile;
      GridQueue.Cells[3, i + 1] := BatchStatusText(FQueue[i].Status);
      GridQueue.Cells[4, i + 1] := FQueue[i].Summary;
    end;
end;

procedure TMediaKitStudioMainForm.UpdateQueueStatus(const AText: string);
begin
  if LblQueueStatus <> nil then
    LblQueueStatus.Caption := AText;
end;

procedure TMediaKitStudioMainForm.SetBatchButtons;
begin
  if BtnBatchStart = nil then
    Exit;
  BtnBatchStart.Enabled := (not FBatchRunning) and (Length(FQueue) > 0);
  BtnBatchCancel.Enabled := FBatchRunning;
  BtnBatchClear.Enabled := not FBatchRunning;
  BtnAudioAddQueue.Enabled := not FBatchRunning;
  BtnAudioBatchAdd.Enabled := not FBatchRunning;
  BtnTranscodeRun.Enabled := not FBatchRunning;
end;

function TMediaKitStudioMainForm.AppendQueueJob(const AIn, AOut: string): Boolean;
var
  n: Integer;
  codec, container: string;
  rate, ch, br: Integer;
begin
  Result := False;
  if Trim(AIn) = '' then
    Exit;
  CurrentAudioOptions(codec, container, rate, ch, br);
  n := Length(FQueue);
  SetLength(FQueue, n + 1);
  FQueue[n] := MakeBatchJob(Trim(AIn), Trim(AOut), codec, container, rate, ch, br);
  RefreshQueueUI;
  UpdateQueueStatus(Format('队列空闲 · 共 %d 项（尚未开始）', [Length(FQueue)]));
  SetBatchButtons;
  Result := True;
end;

procedure TMediaKitStudioMainForm.BtnAudioAddQueueClick(Sender: TObject);
var
  inF, outF: string;
begin
  if FBatchRunning then
    Exit;
  inF := Trim(EditAudioIn.Text);
  if inF = '' then
  begin
    SetStatus('请先填写或浏览选择输入音频');
    Exit;
  end;
  outF := Trim(EditAudioOut.Text);
  if outF = '' then
  begin
    outF := DefaultAudioOutName(inF);
    EditAudioOut.Text := outF;
  end;
  if AppendQueueJob(inF, outF) then
    SetStatus(Format('已加入队列：第 %d 项 %s', [Length(FQueue), ExtractFileName(inF)]));
end;

procedure TMediaKitStudioMainForm.BtnAudioBatchAddClick(Sender: TObject);
var
  i, added: Integer;
  oldIn, oldOut, outF: string;
begin
  if FBatchRunning then
    Exit;
  oldIn := EditAudioIn.Text;
  oldOut := EditAudioOut.Text;
  added := 0;
  OpenDialogAny.Title := '批量选择输入音频文件（可多选）';
  OpenDialogAny.Filter := '音频/媒体 (*.wav;*.mp3;*.aac;*.adts;*.flac;*.opus;*.mp4;*.mkv;*.m4a)|*.wav;*.mp3;*.aac;*.adts;*.flac;*.opus;*.mp4;*.mkv;*.m4a|所有文件 (*.*)|*.*';
  OpenDialogAny.InitialDir := FLastDir;
  OpenDialogAny.Options := [ofAllowMultiSelect, ofFileMustExist, ofEnableSizing];
  try
    if OpenDialogAny.Execute then
    begin
      if OpenDialogAny.Files.Count > 0 then
        FLastDir := ExtractFileDir(OpenDialogAny.Files[0]);
      for i := 0 to OpenDialogAny.Files.Count - 1 do
      begin
        EditAudioIn.Text := OpenDialogAny.Files[i];
        EditAudioOut.Text := '';
        outF := DefaultAudioOutName(OpenDialogAny.Files[i]);
        if AppendQueueJob(OpenDialogAny.Files[i], outF) then
          Inc(added);
      end;
    end;
  finally
    EditAudioIn.Text := oldIn;
    EditAudioOut.Text := oldOut;
    OpenDialogAny.Options := [ofFileMustExist, ofEnableSizing];
  end;
  if added > 0 then
  begin
    AppendLog(MemoAudioLog, Format('[队列] 批量加入 %d 个文件', [added]));
    SetStatus(Format('批量加入 %d 个文件到队列', [added]));
  end;
end;

procedure TMediaKitStudioMainForm.BtnBatchStartClick(Sender: TObject);
var
  i: Integer;
begin
  if FBatchRunning then
    Exit;
  if Length(FQueue) = 0 then
  begin
    SetStatus('队列为空：请先加入至少一项');
    Exit;
  end;
  if FBatchThread <> nil then
  begin
    FBatchThread.Free;
    FBatchThread := nil;
  end;
  for i := 0 to High(FQueue) do
  begin
    FQueue[i].Status := bjsPending;
    FQueue[i].Summary := '';
  end;
  QueueProgress.Position := 0;
  RefreshQueueUI;
  FBatchRunning := True;
  FBatchThread := TBatchTranscodeThread.Create(FQueue, @BatchNotify);
  AppendLog(MemoAudioLog, Format('[队列] 开始：共 %d 项', [Length(FQueue)]));
  UpdateQueueStatus(Format('进行中：0 / %d 已完成', [Length(FQueue)]));
  SetStatus(Format('批量转码中：0 / %d', [Length(FQueue)]));
  SetBatchButtons;
  FBatchThread.Start;
end;

procedure TMediaKitStudioMainForm.BtnBatchCancelClick(Sender: TObject);
begin
  if (not FBatchRunning) or (FBatchThread = nil) then
  begin
    SetStatus('当前没有运行中的队列');
    Exit;
  end;
  FBatchThread.RequestCancel;
  AppendLog(MemoAudioLog, '[队列] 已请求取消：当前任务完成后停止，其余标记为已取消');
  UpdateQueueStatus('正在取消（当前任务完成后停止）…');
  BtnBatchCancel.Enabled := False;
  SetStatus('已请求取消队列');
end;

procedure TMediaKitStudioMainForm.BtnBatchClearClick(Sender: TObject);
begin
  if FBatchRunning then
  begin
    SetStatus('队列运行中，不能清空');
    Exit;
  end;
  SetLength(FQueue, 0);
  QueueProgress.Position := 0;
  RefreshQueueUI;
  UpdateQueueStatus('队列空闲 · 共 0 项');
  SetBatchButtons;
  SetStatus('队列已清空');
end;

procedure TMediaKitStudioMainForm.BatchNotify(Kind: TBatchNotifyKind; AIndex: Integer;
  AOk: Boolean; const AMsg: string);
var
  i, finished, total: Integer;
begin
  total := Length(FQueue);
  if total = 0 then
    Exit;
  case Kind of
    bnJobStart:
      begin
        if (AIndex >= 0) and (AIndex < total) then
        begin
          FQueue[AIndex].Status := bjsRunning;
          FQueue[AIndex].Summary := '正在转码…';
        end;
        RefreshQueueUI;
        UpdateQueueStatus(Format('进行中：第 %d / %d 项 · %s',
          [AIndex + 1, total, ExtractFileName(FQueue[AIndex].InputFile)]));
        SetStatus(Format('批量转码中：第 %d / %d 项', [AIndex + 1, total]));
      end;
    bnJobDone:
      begin
        if (AIndex >= 0) and (AIndex < total) then
        begin
          if AOk then
            FQueue[AIndex].Status := bjsDone
          else if AMsg = '已取消' then
            FQueue[AIndex].Status := bjsCancelled
          else
            FQueue[AIndex].Status := bjsFailed;
          FQueue[AIndex].Summary := AMsg;
          AppendLog(MemoAudioLog, Format('[队列 %d/%d] %s → %s：%s',
            [AIndex + 1, total, ExtractFileName(FQueue[AIndex].InputFile),
             BatchStatusText(FQueue[AIndex].Status), AMsg]));
        end;
        finished := 0;
        for i := 0 to total - 1 do
          if FQueue[i].Status in [bjsDone, bjsFailed, bjsCancelled] then
            Inc(finished);
        QueueProgress.Position := (finished * 100) div total;
        RefreshQueueUI;
        UpdateQueueStatus(Format('进行中：已完成 %d / %d', [finished, total]));
      end;
    bnAllDone:
      begin
        QueueProgress.Position := 100;
        FBatchRunning := False;
        AppendLog(MemoAudioLog, '[队列] ' + AMsg);
        RefreshQueueUI;
        UpdateQueueStatus(AMsg);
        SetBatchButtons;
        SetStatus(AMsg);
      end;
  end;
end;
{ -------------------------------------------------------------------------- }
{ MCP tab                                                                    }
{ -------------------------------------------------------------------------- }

procedure TMediaKitStudioMainForm.StartMcpServer;
var
  port: Integer;
begin
  if (FMcpServer <> nil) and FMcpServer.Started then
    Exit;
  if FMcpCore = nil then
    FMcpCore := TStudioMcpCore.Create;
  if FMcpServer <> nil then
  begin
    FMcpServer.Free;
    FMcpServer := nil;
  end;
  port := StrToIntDef(Trim(EditMcpPort.Text), 19921);
  FMcpServer := TStudioMcpHttpServer.Create(FMcpCore, Trim(EditMcpHost.Text),
    port, Trim(EditMcpToken.Text), '/mcp');
  if FMcpServer.Start then
  begin
    BtnMcpToggle.Caption := '停止 MCP 服务';
    TimerPoll.Enabled := True;
  end
  else
  begin
    AppendLog(MemoMcpLog, 'MCP 服务启动失败：' + FMcpServer.LastError);
    BtnMcpToggle.Caption := '启动 MCP 服务';
    SetStatus('MCP 服务启动失败：' + FMcpServer.LastError);
  end;
  RefreshMcpState;
end;

procedure TMediaKitStudioMainForm.StopMcpServer;
begin
  if FMcpServer <> nil then
  begin
    FMcpServer.Stop;
    FMcpServer.Free;
    FMcpServer := nil;
    BtnMcpToggle.Caption := '启动 MCP 服务';
  end;
  if FMcpCore <> nil then
  begin
    FMcpCore.Free;
    FMcpCore := nil;
  end;
  TimerPoll.Enabled := False;
end;

procedure TMediaKitStudioMainForm.RefreshMcpState;
var
  host, token: string;
  port: Integer;
begin
  host := Trim(EditMcpHost.Text);
  port := StrToIntDef(Trim(EditMcpPort.Text), 19921);
  token := Trim(EditMcpToken.Text);
  LblMcpEndpoint.Caption := 'MCP 端点：http://' + host + ':' + IntToStr(port) + '/mcp';
  if (FMcpServer <> nil) and FMcpServer.Started then
  begin
    LblMcpState.Caption := Format('状态：运行中 · %s:%d · 请求 %d 次 · 工具调用 %d 次（错误 %d）',
      [host, port, FMcpCore.RequestCount, FMcpCore.ToolCallCount, FMcpCore.ToolErrorCount]);
    LblMcpState.Font.Color := GZPalette.Success;
  end
  else if (token = '') then
  begin
    LblMcpState.Caption := '状态：未启动（Token 为空表示不鉴权，建议填写 Token）';
    LblMcpState.Font.Color := GZPalette.Warning;
  end
  else
  begin
    LblMcpState.Caption := '状态：未启动';
    LblMcpState.Font.Color := GZPalette.Muted;
  end;
end;

procedure TMediaKitStudioMainForm.BtnMcpToggleClick(Sender: TObject);
begin
  if (FMcpServer <> nil) and FMcpServer.Started then
  begin
    AppendLog(MemoMcpLog, 'MCP 服务已停止');
    StopMcpServer;
    RefreshMcpState;
    SetStatus('MCP 服务已停止');
    Exit;
  end;
  StartMcpServer;
  if (FMcpServer <> nil) and FMcpServer.Started then
  begin
    AppendLog(MemoMcpLog, 'MCP 服务已启动：' + FMcpServer.Url);
    SetStatus('MCP 服务已启动：' + FMcpServer.Url);
  end;
end;

procedure TMediaKitStudioMainForm.PageMainChange(Sender: TObject);
begin
  if PageMain.ActivePage = TabMcp then
    RefreshMcpState;
end;

procedure TMediaKitStudioMainForm.TimerPollTimer(Sender: TObject);
var
  lines: TStringList;
begin
  if FMcpCore = nil then
    Exit;
  lines := TStringList.Create;
  try
    FMcpCore.DrainLog(lines);
    if lines.Count > 0 then
    begin
      MemoMcpLog.Lines.BeginUpdate;
      try
        MemoMcpLog.Lines.AddStrings(lines);
        if MemoMcpLog.Lines.Count > 300 then
          while MemoMcpLog.Lines.Count > 300 do
            MemoMcpLog.Lines.Delete(0);
        MemoMcpLog.SelStart := Length(MemoMcpLog.Text);
        MemoMcpLog.SelLength := 0;
      finally
        MemoMcpLog.Lines.EndUpdate;
      end;
    end;
  finally
    lines.Free;
  end;
  RefreshMcpState;
end;

{ -------------------------------------------------------------------------- }
{ Theme / About / Menu                                                       }
{ -------------------------------------------------------------------------- }

procedure TMediaKitStudioMainForm.BtnToggleThemeClick(Sender: TObject);
begin
  FLight := not FLight;
  SetZTheme(FLight);
  ApplyTheme;
  RefreshMcpState;
end;

procedure TMediaKitStudioMainForm.MiToggleThemeClick(Sender: TObject);
begin
  BtnToggleThemeClick(Sender);
end;

procedure TMediaKitStudioMainForm.BtnAboutClick(Sender: TObject);
var
  dlg: TMediaKitStudioAboutForm;
begin
  dlg := TMediaKitStudioAboutForm.Create(Application);
  try
    dlg.ApplyThemeFor(FLight);
    dlg.ShowModal;
  finally
    dlg.Free;
  end;
end;

procedure TMediaKitStudioMainForm.MiAboutClick(Sender: TObject);
begin
  BtnAboutClick(Sender);
end;

procedure TMediaKitStudioMainForm.MiExitClick(Sender: TObject);
begin
  Close;
end;

{ -------------------------------------------------------------------------- }
{ Demo data for screenshots / UI smoke                                       }
{ -------------------------------------------------------------------------- }

procedure TMediaKitStudioMainForm.PrepareDemoData;
var
  base, demo, rawV, rawA, flac, mcpJson: string;
  res: TStudioOutcome;
begin
  { Screenshot mode keeps the demo files in a relative folder so no machine-
    specific absolute path (drive letter, user directory) is ever shown in the
    captured UI; normal runs still use the system temp directory. }
  if FShotPath <> '' then
    base := 'zms_shot'
  else
    base := IncludeTrailingPathDelimiter(GetTempDir) + 'zms_shot';
  ForceDirectories(base);
  demo := base + '\demo.mp4';
  rawV := base + '\demo.h264';
  rawA := base + '\demo.aac';
  flac := base + '\tone.flac';

  if not FileExists(demo) then
    OpGenerateDemo(demo, 'mp4', 'h264', 'aac', 160, 120, 30, 30, 28, res);
  EditProbePath.Text := demo;
  RunProbeInternal;

  EditDemuxIn.Text := demo;
  EditDemuxVOut.Text := rawV;
  EditDemuxAOut.Text := rawA;
  RunDemuxInternal;
  EditMuxVideo.Text := rawV;
  EditMuxAudio.Text := rawA;
  EditMuxOut.Text := base + '\remux.mkv';
  ComboMuxFormat.ItemIndex := 1;
  ComboMuxAudioCodec.ItemIndex := 0;
  EditMuxFps.Text := '30';
  RunMuxInternal;

  if not FileExists(flac) then
    OpGenerateDemo(flac, 'flac', 'none', 'flac', 0, 0, 45, 30, 0, res);
  EditAudioIn.Text := flac;
  EditAudioOut.Text := base + '\tone_mp3.mp4';
  ComboAudioCodec.ItemIndex := 0;
  ComboAudioContainer.ItemIndex := 0;
  ComboAudioRate.ItemIndex := 0;
  ComboAudioChannels.ItemIndex := 0;
  ComboAudioBitrate.ItemIndex := 0;
  RunTranscodeInternal;

  { v1.1: demo queue with two batch jobs (screenshot stays in relative dir) }
  SetLength(FQueue, 0);
  ComboAudioCodec.ItemIndex := 0;
  ComboAudioContainer.ItemIndex := 0;
  AppendQueueJob(flac, base + '\tone_batch_a.mp4');
  ComboAudioCodec.ItemIndex := 2;
  ComboAudioContainer.ItemIndex := 3;
  AppendQueueJob(flac, base + '\tone_batch_b.flac');
  ComboAudioCodec.ItemIndex := 0;
  ComboAudioContainer.ItemIndex := 0;
  BtnBatchStartClick(nil);
  while FBatchRunning do
  begin
    Application.ProcessMessages;
    Sleep(20);
  end;

  EditMcpHost.Text := '127.0.0.1';
  EditMcpPort.Text := '19931';
  EditMcpToken.Text := 'mediastudio-demo-token';
  StartMcpServer;
  if FMcpCore <> nil then
  begin
    FMcpCore.HandleJsonText('{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"zms-demo","version":"1.0"}}}');
    FMcpCore.HandleJsonText('{"jsonrpc":"2.0","method":"notifications/initialized","params":{}}');
    FMcpCore.HandleJsonText('{"jsonrpc":"2.0","id":2,"method":"tools/list"}');
    FMcpCore.HandleJsonText('{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"mediakit_ping","arguments":{}}}');
    mcpJson := '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"mediakit_probe","arguments":{"path":"' + JsonEscapeStr(demo) + '"}}}';
    FMcpCore.HandleJsonText(mcpJson);
    mcpJson := '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"mediakit_format_center","arguments":{"filter":"mp4"}}}';
    FMcpCore.HandleJsonText(mcpJson);
  end;
  TimerPollTimer(Self);
  SelectTab(FShotTab);
  RefreshMcpState;
end;

procedure TMediaKitStudioMainForm.PrepareAboutShot;
begin
  FAboutForm := TMediaKitStudioAboutForm.Create(Application);
  FAboutForm.ApplyThemeFor(FLight);
  FAboutForm.Show;
end;

procedure TMediaKitStudioMainForm.DoShot;
begin
  if FShotPath <> '' then
  begin
    CaptureControlClient(Self, FShotPath);
    SetStatus('截图已保存：' + FShotPath);
  end;
end;

procedure TMediaKitStudioMainForm.DoUiSmoke;
var
  L: TStringList;
  pass, fail: Integer;

  procedure Check(const AName: string; AOk: Boolean);
  begin
    if AOk then
    begin
      Inc(pass);
      L.Add('PASS  ' + AName);
    end
    else
    begin
      Inc(fail);
      L.Add('FAIL  ' + AName);
    end;
  end;

var
  colorBefore: TColor;
  cancelJobs: TBatchJobArray;
  cancelThread: TBatchTranscodeThread;
  cancelOk: Boolean;
begin
  pass := 0;
  fail := 0;
  L := TStringList.Create;
  try
    Check('four tabs in PageMain', PageMain.PageCount = 4);
    Check('probe track grid filled by real probe', (GridProbeTracks.RowCount >= 3) and
      ((GridProbeTracks.Cells[0, 1] <> '') and (GridProbeTracks.Cells[0, 1] <> '（尚无探测结果）')));
    Check('probe memo has report text', MemoProbeResult.Lines.Count > 6);
    Check('convert log has demux + mux entries', (Pos('[解封装]', MemoConvertLog.Text) > 0) and
      (Pos('[封装]', MemoConvertLog.Text) > 0));
    Check('audio log has transcode result', Pos('转码完成', MemoAudioLog.Text) > 0);
    Check('batch queue grid lists 2 jobs', GridQueue.RowCount = 3);
    Check('batch queue progress 100 percent + 2 done', (QueueProgress.Position = 100) and (GridQueue.Cells[3, 1] = '完成') and (GridQueue.Cells[3, 2] = '完成'));
    Check('audio log contains batch summary', Pos('队列结束：成功 2', MemoAudioLog.Text) > 0);
    Check('queue status label reports result', Pos('成功 2', LblQueueStatus.Caption) > 0);
    SetLength(cancelJobs, 2);
    cancelJobs[0] := MakeBatchJob('a.wav', 'b.mp4', 'mp3', 'auto', 0, 0, 0);
    cancelJobs[1] := MakeBatchJob('c.wav', 'd.mp4', 'mp3', 'auto', 0, 0, 0);
    cancelThread := TBatchTranscodeThread.Create(cancelJobs, nil);
    cancelThread.RequestCancel;
    cancelThread.Start;
    cancelThread.WaitFor;
    cancelOk := (cancelThread.DoneCount = 0) and (cancelThread.FailedCount = 0) and (cancelThread.CancelledCount = 2);
    cancelThread.Free;
    Check('batch cancel skips pending jobs', cancelOk);
    Check('mcp tools grid lists 7 tools', GridMcpTools.RowCount = 8);
    Check('mcp server started', (FMcpServer <> nil) and FMcpServer.Started);
    Check('mcp log contains initialize + tools/call', (Pos('initialize', MemoMcpLog.Text) > 0) and
      (Pos('tools/call', MemoMcpLog.Text) > 0));
    colorBefore := Color;
    BtnToggleThemeClick(nil);
    Check('theme toggle changes form color', Color <> colorBefore);
    BtnToggleThemeClick(nil);
    Check('theme toggle returns to original color', Color = colorBefore);
    L.Insert(0, 'checks=' + IntToStr(pass + fail));
    L.Add('failed=' + IntToStr(fail));
    if fail = 0 then
      L.Add('RESULT: PASS')
    else
      L.Add('RESULT: FAIL');
    L.SaveToFile(FUiSmokePath, TEncoding.UTF8);
  finally
    L.Free;
  end;
end;

procedure TMediaKitStudioMainForm.TimerShotTimer(Sender: TObject);
begin
  if FShotDone then
    Exit;
  FShotDone := True;
  TimerShot.Enabled := False;
  Application.ProcessMessages;
  Sleep(250);
  Application.ProcessMessages;
  if FUiSmokePath <> '' then
    DoUiSmoke
  else if FAboutShotPath <> '' then
  begin
    if FAboutForm <> nil then
    begin
      try
        CaptureControlClient(FAboutForm, FAboutShotPath);
      except
      end;
      FAboutForm.Close;
    end;
  end
  else
    DoShot;
  Close;
end;

procedure TMediaKitStudioMainForm.CaptureControlClient(AControl: TWinControl; const APath: string);
{$IFDEF MSWINDOWS}
var
  R: Windows.TRect;
  P: Windows.TPoint;
  W, H, I, Tries: Integer;
  Bmp: Graphics.TBitmap;
  DC: HDC;
  Png: TPortableNetworkGraphic;
  FgW, HitW: HWND;
  Pc: Windows.TPoint;
  FgThread: DWORD;
  Raised: Boolean;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  { Screen capture with a foreground guard: the form is raised topmost and our
    thread is attached to the current foreground thread so SetForegroundWindow
    is honoured; the shot is taken only once our own window really sits on top
    of its client center (retry up to 2s). This keeps overlapping always-on-top
    windows (chat client, notifications) out of the screenshot. }
    FgThread := GetWindowThreadProcessId(GetForegroundWindow, nil);
  AttachThreadInput(GetCurrentThreadId, FgThread, True);
  try
    SetWindowPos(AControl.Handle, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_SHOWWINDOW);
    BringWindowToTop(AControl.Handle);
    SetForegroundWindow(AControl.Handle);
  finally
    AttachThreadInput(GetCurrentThreadId, FgThread, False);
  end;
  if not Windows.GetClientRect(AControl.Handle, R) then
    Exit;
  W := R.Right - R.Left;
  H := R.Bottom - R.Top;
  if (W <= 0) or (H <= 0) then
    Exit;
  P.X := 0;
  P.Y := 0;
  if not Windows.ClientToScreen(AControl.Handle, P) then
    Exit;
  Tries := 20;
  for I := 1 to Tries do
  begin
    Application.ProcessMessages;
    Sleep(100);
    FgW := GetForegroundWindow;
    Pc.X := P.X + W div 2;
    Pc.Y := P.Y + H div 2;
    HitW := WindowFromPoint(Pc);
    Raised := (FgW = AControl.Handle) and ((HitW = AControl.Handle) or IsChild(AControl.Handle, HitW));
    if Raised then
      Break;
    AttachThreadInput(GetCurrentThreadId, GetWindowThreadProcessId(FgW, nil), True);
    try
      SetWindowPos(AControl.Handle, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_SHOWWINDOW);
      BringWindowToTop(AControl.Handle);
    finally
      AttachThreadInput(GetCurrentThreadId, GetWindowThreadProcessId(FgW, nil), False);
    end;
  end;
  Bmp := Graphics.TBitmap.Create;
  try
    Bmp.SetSize(W, H);
    Bmp.Canvas.Brush.Color := clBlack;
    Bmp.Canvas.FillRect(0, 0, W, H);
    DC := GetDC(0);
    try
      BitBlt(Bmp.Canvas.Handle, 0, 0, W, H, DC, P.X, P.Y, SRCCOPY);
    finally
      ReleaseDC(0, DC);
    end;
    Png := TPortableNetworkGraphic.Create;
    try
      Png.Assign(Bmp);
      Png.SaveToFile(APath);
    finally
      Png.Free;
    end;
  finally
    Bmp.Free;
    SetWindowPos(AControl.Handle, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_SHOWWINDOW);
  end;
  {$ENDIF}
end;
end.