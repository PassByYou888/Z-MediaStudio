unit MediaKitStudio.Theme;

{ Z-MediaStudio v3 design tokens — single source of truth.
  See docs/DESIGN.md. One semantic layer, two modes (light / dark).
  Components must reference semantic roles (Bg, Surface, Text, Accent…)
  and never hard-code colours. 4pt spacing grid, 6/8/12 radii,
  solid surfaces only (no gradients, no glow) per Z-KB 92 · 03 / 13 / 35. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, MediaKitStudio.Render;

type
  TStudioPalette = record
    Dark: Boolean;
    { surfaces }
    Bg, Bg2, Surface, Surface2, Inset, Border, BorderSoft: TMediaColor;
    { text }
    Text, Text2, Muted: TMediaColor;
    { intent }
    Accent, Accent2, Success, Warning, Danger: TMediaColor;
    { soft tints (already carry alpha) }
    AccentSoft, SuccessSoft, WarningSoft, DangerSoft: TMediaColor;
    { focus ring / overlay }
    Focus, Overlay: TMediaColor;
  end;

function StudioPalette(ADark: Boolean): TStudioPalette;
function StudioSoft(AColor: TMediaColor; AAlpha: Byte): TMediaColor;

const
  { spacing scale: 4pt grid }
  Space1 = 4;
  Space2 = 8;
  Space3 = 12;
  Space4 = 16;
  Space5 = 24;
  Space6 = 32;
  { radii }
  RadiusSm = 6;
  RadiusMd = 8;
  RadiusLg = 12;
  { type scale (surface px) }
  TypeMicro = 11;
  TypeCaption = 11.5;
  TypeBody = 13;
  TypeTitle = 17;
  TypeDisplay = 19;
  { window chrome }
  TopBarH = 64;
  NavW = 212;
  InspectorW = 312;
  StatusH = 30;
  TaskBarH = 72;
  StudioVersionLabel = '3.1.0';

implementation

function Hex(const S: string): TMediaColor;
begin
  Result := MediaRGB(StrToIntDef('$' + Copy(S, 1, 2), 255),
    StrToIntDef('$' + Copy(S, 3, 2), 255),
    StrToIntDef('$' + Copy(S, 5, 2), 255));
end;

function StudioSoft(AColor: TMediaColor; AAlpha: Byte): TMediaColor;
begin
  Result := MediaAlpha(AColor, AAlpha);
end;

function StudioPalette(ADark: Boolean): TStudioPalette;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Dark := ADark;
  if ADark then
  begin
    { deep blue-grey stack, 4 surface levels via luminance }
    Result.Bg := Hex('0D1117');
    Result.Bg2 := Hex('131922');
    Result.Surface := Hex('19212C');
    Result.Surface2 := Hex('212B39');
    Result.Inset := Hex('0F141B');
    Result.Border := Hex('2D3949');
    Result.BorderSoft := Hex('222C3A');
    Result.Text := Hex('E9EFF6');
    Result.Text2 := Hex('A9B7C8');
    Result.Muted := Hex('7D8B9E');
    Result.Accent := Hex('5C95FF');
    Result.Accent2 := Hex('7FB0FF');
    Result.Success := Hex('46C98F');
    Result.Warning := Hex('E4A94F');
    Result.Danger := Hex('F26D7D');
    Result.Focus := Hex('8DB9FF');
  end
  else
  begin
    Result.Bg := Hex('F2F4F8');
    Result.Bg2 := Hex('FFFFFF');
    Result.Surface := Hex('FFFFFF');
    Result.Surface2 := Hex('F6F8FB');
    Result.Inset := Hex('EEF1F6');
    Result.Border := Hex('D4DBE5');
    Result.BorderSoft := Hex('E4E9F0');
    Result.Text := Hex('16202E');
    Result.Text2 := Hex('47586E');
    Result.Muted := Hex('6F8095');
    Result.Accent := Hex('2563EB');
    Result.Accent2 := Hex('3B7BF2');
    Result.Success := Hex('0D895E');
    Result.Warning := Hex('A45F00');
    Result.Danger := Hex('CC374D');
    Result.Focus := Hex('2563EB');
  end;
  if ADark then
  begin
    Result.AccentSoft := StudioSoft(Result.Accent, 44);
    Result.SuccessSoft := StudioSoft(Result.Success, 36);
    Result.WarningSoft := StudioSoft(Result.Warning, 36);
    Result.DangerSoft := StudioSoft(Result.Danger, 36);
    Result.Overlay := MediaRGB(4, 8, 14, 170);
  end
  else
  begin
    Result.AccentSoft := StudioSoft(Result.Accent, 24);
    Result.SuccessSoft := StudioSoft(Result.Success, 22);
    Result.WarningSoft := StudioSoft(Result.Warning, 26);
    Result.DangerSoft := StudioSoft(Result.Danger, 22);
    Result.Overlay := MediaRGB(15, 23, 42, 110);
  end;
end;

end.