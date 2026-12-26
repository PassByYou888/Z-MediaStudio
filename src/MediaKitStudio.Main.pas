{ Z-MediaStudio 2.0 host window: the .lfm only hosts a PaintBox, a hidden
  TEdit for inline text editing, timers and file dialogs. All visible
  interface pixels are produced by MediaKitStudio.Shell on a GDI+ surface. }

unit MediaKitStudio.Main;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  LCLType, MediaKitStudio.Shell, MediaKitStudio.Core;

type
  TMediaKitStudioMainForm = class(TForm)
    PaintShell: TPaintBox;
    EditInput: TEdit;
    TimerTick: TTimer;
    TimerShot: TTimer;
    DlgOpen: TOpenDialog;
    DlgSave: TSaveDialog;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormResize(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure PaintShellPaint(Sender: TObject);
    procedure PaintShellMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure PaintShellMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure PaintShellMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure EditInputKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure EditInputExit(Sender: TObject);
    procedure TimerTickTimer(Sender: TObject);
    procedure TimerShotTimer(Sender: TObject);
  private
    FShell: TMediaShell;
    FShotPath: string;
    FShotPage: Integer;
    FShotTab: Integer;
    FShotDark: Boolean;
    FShotDemo: string;
    FUiSmokePath: string;
    FShotStart: QWord;
    FShotDone: Boolean;
    FMinShotMs: QWord;
    function ArgValue(const AName, ADef: string): string;
  public
  end;

var
  ZMediaStudioMainForm: TMediaKitStudioMainForm;

implementation

{$R *.lfm}

{$IFDEF MSWINDOWS}
uses Windows;
{$ENDIF}

function TMediaKitStudioMainForm.ArgValue(const AName, ADef: string): string;
var
  i: Integer;
  s: string;
begin
  Result := ADef;
  for i := 1 to ParamCount do
  begin
    s := ParamStr(i);
    if SameText(s, AName) and (i < ParamCount) then
      Exit(ParamStr(i + 1));
    if Copy(s, 1, Length(AName) + 1) = AName + '=' then
      Exit(Copy(s, Length(AName) + 2, MaxInt));
  end;
end;


procedure TMediaKitStudioMainForm.FormCreate(Sender: TObject);
begin
{$IFDEF MSWINDOWS}
  try
    Application.Icon.Handle := LoadIconW(GetModuleHandle(nil), 'MAINICON');
  except
  end;
{$ENDIF}
  FShotDone := False;
  FShotPath := ArgValue('--demo-shot', '');
  FShotPage := StrToIntDef(ArgValue('--shot-page', '0'), 0);
  FShotTab := StrToIntDef(ArgValue('--shot-tab', '0'), 0);
  FShotDark := not SameText(ArgValue('--shot-theme', 'dark'), 'light');
  FShotDemo := ArgValue('--shot-demo', '');
  FUiSmokePath := ArgValue('--ui-smoke', '');
  DlgOpen.Filter := '所有文件|*.*';
  DlgSave.Filter := '所有文件|*.*';
  FShell := TMediaShell.Create(PaintShell, EditInput, DlgOpen, DlgSave);
  FShell.SetStartupScreen(FShotPage, FShotDark, FShotTab);
  FMinShotMs := 900;
  if FShotDemo = 'player' then FMinShotMs := 1500
  else if FShotDemo = 'stream' then FMinShotMs := 1200
  else if FShotDemo = 'video' then FMinShotMs := 900
  else if FShotDemo = 'audio' then FMinShotMs := 900
  else if FShotDemo = 'mux' then FMinShotMs := 900
  else if FShotDemo = 'streamserver' then FMinShotMs := 900
  else if FShotDemo = 'mcp' then FMinShotMs := 900;
  if (FShotPath <> '') or (FUiSmokePath <> '') then
  begin
    FShotStart := GetTickCount64;
    TimerShot.Enabled := True;
  end;
end;

procedure TMediaKitStudioMainForm.FormDestroy(Sender: TObject);
begin
  TimerTick.Enabled := False;
  TimerShot.Enabled := False;
  FreeAndNil(FShell);
end;

procedure TMediaKitStudioMainForm.FormShow(Sender: TObject);
begin
  if (FShell <> nil) and (FShotDemo <> '') then
    FShell.PrepareDemo(FShotDemo);
  Self.SetFocus;
end;

procedure TMediaKitStudioMainForm.FormResize(Sender: TObject);
begin
  if (FShell <> nil) and (PaintShell <> nil) then
    PaintShell.Invalidate;
end;

procedure TMediaKitStudioMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if FShell <> nil then
    FShell.HandleCloseQuery(CanClose);
end;

procedure TMediaKitStudioMainForm.PaintShellPaint(Sender: TObject);
begin
  if FShell <> nil then
    FShell.Paint(PaintShell.ClientWidth, PaintShell.ClientHeight, PaintShell.Canvas.Handle);
end;

procedure TMediaKitStudioMainForm.PaintShellMouseDown(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if FShell <> nil then
    FShell.MouseDown(X, Y, Button);
end;

procedure TMediaKitStudioMainForm.PaintShellMouseMove(Sender: TObject;
  Shift: TShiftState; X, Y: Integer);
begin
  if FShell <> nil then
    FShell.MouseMove(X, Y, Shift);
end;

procedure TMediaKitStudioMainForm.PaintShellMouseUp(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if FShell <> nil then
    FShell.MouseUp(X, Y);
end;

procedure TMediaKitStudioMainForm.EditInputKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if FShell <> nil then
    FShell.EditKeyDown(Sender, Key, Shift);
end;

procedure TMediaKitStudioMainForm.EditInputExit(Sender: TObject);
begin
  if FShell <> nil then
    FShell.EditExit;
end;

procedure TMediaKitStudioMainForm.TimerTickTimer(Sender: TObject);
begin
  if FShell <> nil then
    FShell.Tick;
end;

procedure TMediaKitStudioMainForm.TimerShotTimer(Sender: TObject);
var
  elapsed: QWord;
  L: TStringList;
  report: string;
begin
  if FShotDone then Exit;
  elapsed := GetTickCount64 - FShotStart;
  if FUiSmokePath <> '' then
  begin
    if elapsed < 1100 then Exit;
    FShotDone := True;
    TimerShot.Enabled := False;
    report := FShell.UiSmokeReport;
    L := TStringList.Create;
    try
      L.Text := report;
      L.SaveToFile(FUiSmokePath);
    finally
      L.Free;
    end;
    Close;
    Exit;
  end;
  if FShotPath = '' then Exit;
  if elapsed < FMinShotMs then Exit;
  if not FShell.WorkIdle then
  begin
    if elapsed < 12000 then Exit;
  end;
  if elapsed < FMinShotMs + 250 then Exit;
  FShotDone := True;
  TimerShot.Enabled := False;
  FShell.Tick;
  PaintShell.Repaint;
  FShell.SaveScreenshot(FShotPath);
  Close;
end;

end.