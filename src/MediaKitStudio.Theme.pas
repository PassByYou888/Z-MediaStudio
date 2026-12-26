unit MediaKitStudio.Theme;

{ Z-MediaStudio theme palette shared by all LCL forms.
  All visible interfaces are standard LCL controls defined in .lfm files;
  this unit only assigns colors and fonts for the light / dark skin. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Graphics, Controls, Forms, StdCtrls, Grids, ComCtrls,
  ExtCtrls, Buttons, Dialogs;

type
  TZPalette = record
    Light: Boolean;
    Bg, Surface, SurfaceAlt, Header, Border: TColor;
    Text, Muted, Accent, AccentSoft: TColor;
    Success, Warning, Danger: TColor;
    RowReadyBg, RowReadyText, RowDimBg, RowDimText, SelectionBg: TColor;
    InputBg, GridLine, StatusBg, StatusText: TColor;
  end;

var
  GZPalette: TZPalette;

procedure SetZTheme(ALight: Boolean);
function ThemeIsLight: Boolean;
procedure ApplyZFonts(AControl: TControl);
procedure SetLabelTone(ALabel: TLabel; AColor: TColor);
procedure StyleMemo(AMemo: TMemo; AReadOnlyBg: TColor);
procedure StyleEdit(AEdit: TEdit);
procedure StyleCombo(ACombo: TComboBox);
procedure StyleGrid(AGrid: TStringGrid; AFixedRows: Integer);
procedure StyleStatusBar(ABar: TStatusBar);
procedure StyleGroup(AGroup: TGroupBox);
procedure StylePanel(APanel: TPanel);

implementation

function ZRGB(R, G, B: Byte): TColor;
begin
  Result := TColor(R or (Integer(G) shl 8) or (Integer(B) shl 16));
end;

procedure SetZTheme(ALight: Boolean);
begin
  GZPalette.Light := ALight;
  if ALight then
  begin
    GZPalette.Bg := ZRGB(244, 247, 251);
    GZPalette.Surface := ZRGB(255, 255, 255);
    GZPalette.SurfaceAlt := ZRGB(239, 243, 249);
    GZPalette.Header := ZRGB(255, 255, 255);
    GZPalette.Border := ZRGB(208, 215, 226);
    GZPalette.Text := ZRGB(31, 41, 55);
    GZPalette.Muted := ZRGB(86, 101, 122);
    GZPalette.Accent := ZRGB(15, 108, 189);
    GZPalette.AccentSoft := ZRGB(230, 242, 251);
    GZPalette.Success := ZRGB(21, 128, 61);
    GZPalette.Warning := ZRGB(180, 83, 9);
    GZPalette.Danger := ZRGB(185, 28, 28);
    GZPalette.RowReadyBg := ZRGB(234, 246, 255);
    GZPalette.RowReadyText := ZRGB(11, 79, 108);
    GZPalette.RowDimBg := ZRGB(241, 245, 249);
    GZPalette.RowDimText := ZRGB(100, 116, 139);
    GZPalette.SelectionBg := ZRGB(214, 234, 248);
    GZPalette.InputBg := ZRGB(255, 255, 255);
    GZPalette.GridLine := ZRGB(226, 232, 240);
    GZPalette.StatusBg := ZRGB(255, 255, 255);
    GZPalette.StatusText := ZRGB(51, 65, 85);
  end
  else
  begin
    GZPalette.Bg := ZRGB(17, 24, 39);
    GZPalette.Surface := ZRGB(31, 41, 55);
    GZPalette.SurfaceAlt := ZRGB(24, 33, 47);
    GZPalette.Header := ZRGB(24, 33, 47);
    GZPalette.Border := ZRGB(55, 65, 81);
    GZPalette.Text := ZRGB(243, 244, 246);
    GZPalette.Muted := ZRGB(156, 163, 175);
    GZPalette.Accent := ZRGB(56, 189, 248);
    GZPalette.AccentSoft := ZRGB(12, 74, 110);
    GZPalette.Success := ZRGB(74, 222, 128);
    GZPalette.Warning := ZRGB(251, 191, 36);
    GZPalette.Danger := ZRGB(248, 113, 113);
    GZPalette.RowReadyBg := ZRGB(18, 52, 71);
    GZPalette.RowReadyText := ZRGB(224, 242, 254);
    GZPalette.RowDimBg := ZRGB(21, 30, 43);
    GZPalette.RowDimText := ZRGB(124, 139, 161);
    GZPalette.SelectionBg := ZRGB(30, 58, 95);
    GZPalette.InputBg := ZRGB(17, 24, 39);
    GZPalette.GridLine := ZRGB(43, 54, 72);
    GZPalette.StatusBg := ZRGB(15, 22, 34);
    GZPalette.StatusText := ZRGB(203, 213, 225);
  end;
end;

function ThemeIsLight: Boolean;
begin
  Result := GZPalette.Light;
end;

procedure ApplyZFonts(AControl: TControl);
begin
  if AControl = nil then
    Exit;
  AControl.Font.Name := 'Microsoft YaHei UI';
  if AControl.Font.Size < 9 then
    AControl.Font.Size := 9;
end;

procedure SetLabelTone(ALabel: TLabel; AColor: TColor);
begin
  if ALabel <> nil then
    ALabel.Font.Color := AColor;
end;

procedure StyleMemo(AMemo: TMemo; AReadOnlyBg: TColor);
begin
  if AMemo = nil then
    Exit;
  AMemo.Color := AReadOnlyBg;
  AMemo.Font.Color := GZPalette.Text;
  AMemo.Font.Name := 'Microsoft YaHei UI';
  if AMemo.Font.Size < 9 then
    AMemo.Font.Size := 9;
  AMemo.BorderStyle := bsNone;
end;

procedure StyleEdit(AEdit: TEdit);
begin
  if AEdit = nil then
    Exit;
  AEdit.Color := GZPalette.InputBg;
  AEdit.Font.Color := GZPalette.Text;
  AEdit.Font.Name := 'Microsoft YaHei UI';
  if AEdit.Font.Size < 9 then
    AEdit.Font.Size := 9;
end;

procedure StyleCombo(ACombo: TComboBox);
begin
  if ACombo = nil then
    Exit;
  ACombo.Color := GZPalette.InputBg;
  ACombo.Font.Color := GZPalette.Text;
  ACombo.Font.Name := 'Microsoft YaHei UI';
  ACombo.Font.Size := 10;
end;

procedure StyleGrid(AGrid: TStringGrid; AFixedRows: Integer);
begin
  if AGrid = nil then
    Exit;
  AGrid.Color := GZPalette.Surface;
  AGrid.FixedColor := GZPalette.SurfaceAlt;
  AGrid.Font.Color := GZPalette.Text;
  AGrid.Font.Name := 'Microsoft YaHei UI';
  if AGrid.Font.Size < 9 then
    AGrid.Font.Size := 9;
  AGrid.FixedRows := AFixedRows;
  AGrid.FixedCols := 0;
end;

procedure StyleStatusBar(ABar: TStatusBar);
begin
  if ABar = nil then
    Exit;
  ABar.Color := GZPalette.StatusBg;
  ABar.Font.Color := GZPalette.StatusText;
  ABar.Font.Name := 'Microsoft YaHei UI';
  if ABar.Font.Size < 9 then
    ABar.Font.Size := 9;
end;

procedure StyleGroup(AGroup: TGroupBox);
begin
  if AGroup = nil then
    Exit;
  AGroup.Color := GZPalette.Surface;
  AGroup.Font.Color := GZPalette.Text;
  AGroup.Font.Name := 'Microsoft YaHei UI';
end;

procedure StylePanel(APanel: TPanel);
begin
  if APanel = nil then
    Exit;
  APanel.Color := GZPalette.Bg;
  APanel.Font.Color := GZPalette.Text;
end;

initialization
  SetZTheme(True);
end.