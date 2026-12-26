unit MediaKitStudio.Render;

{ Z-Studio embedded render layer: a small double-buffered, anti-aliased
  vector surface built on the Windows GDI+ flat API. It exists so the
  application can paint a modern dashboard while remaining a single
  self-contained Lazarus/FPC project (no LCL controls, no external units). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Windows, Graphics, MediaKitStudio.GdiPlus;

type
  TMediaColor = ARGB;

  TMediaTextAlign = (maLeft, maCenter, maRight);

  TMediaSurface = class
  private
    FWidth, FHeight: Integer;
    FDC: HDC;
    FBitmap: HBITMAP;
    FOldBitmap: HGDIOBJ;
    FBits: Pointer;
    FGraphics: GPGRAPHICS;
    FToken: ULONG_PTR;
    FGdiplusReady: Boolean;
    FFamily: GPFONTFAMILY;
    FFamilyName: string;
    FBrushes: array of record Color: ARGB; Handle: GPBRUSH; end;
    FFonts: array of record SizeKey: Integer; Handle: GPFONT; end;
    FImages: array of record
      Path: string;
      Handle: GPIMAGE;
      W, H: Integer;
    end;
    FLastError: string;
    procedure EnsureGraphics;
    procedure ReleaseBitmap;
    function GetImage(const FileName: string): Integer;
    function GetFamily: GPFONTFAMILY;
    function GetBrush(Color: ARGB): GPBRUSH;
    function GetFont(SizePx: Single; Bold: Boolean): GPFONT;
    function MakeRoundPath(X, Y, W, H, R: Single): GPPATH;
    function MakeFormat(Align: TMediaTextAlign; Wrap, Ellipsis: Boolean): GPSTRINGFORMAT;
    function ToWide(const S: string): UnicodeString;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Resize(AWidth, AHeight: Integer);
    procedure BeginFrame;
    procedure EndFrame(TargetDC: HDC; DestX, DestY: Integer);
    procedure Clear(Color: TMediaColor);
    procedure FillRect(X, Y, W, H: Single; Color: TMediaColor);
    procedure FillGradientRect(X, Y, W, H: Single; Color1, Color2: TMediaColor; Vertical: Boolean = True);
    procedure FillRoundRect(X, Y, W, H, R: Single; Color: TMediaColor);
    procedure FillRoundRectGradient(X, Y, W, H, R: Single; Color1, Color2: TMediaColor; Vertical: Boolean = True);
    procedure StrokeRoundRect(X, Y, W, H, R: Single; Color: TMediaColor; LineWidth: Single = 1);
    procedure StrokeRoundRectGradient(X, Y, W, H, R: Single; Color1, Color2: TMediaColor; Vertical: Boolean = True; LineWidth: Single = 1);
    procedure FillCircle(CX, CY, R: Single; Color: TMediaColor);
    procedure StrokeCircle(CX, CY, R: Single; Color: TMediaColor; LineWidth: Single = 1);
    procedure Line(X1, Y1, X2, Y2: Single; Color: TMediaColor; LineWidth: Single = 1);
    procedure Arc(CX, CY, R, StartAngle, SweepAngle: Single; Color: TMediaColor; LineWidth: Single = 1.5);
    procedure StrokeLine(X1, Y1, X2, Y2: Single; Color: TMediaColor; LineWidth: Single = 1);
    procedure PushClipRect(X, Y, W, H: Single);
    procedure PushClipRound(X, Y, W, H, R: Single);
    procedure ResetClip;
    function TextWidth(const S: string; SizePx: Single; Bold: Boolean = False): Single;
    function LineHeight(SizePx: Single): Single;
    function MeasureWrapped(const S: string; MaxWidth, SizePx: Single; Bold: Boolean = False; LineSpacing: Single = 1.55): Single;
    procedure Text(const S: string; X, Y, MaxWidth, SizePx: Single; Color: TMediaColor;
      Bold: Boolean = False; Align: TMediaTextAlign = maLeft; Ellipsis: Boolean = False);
    function Paragraph(const S: string; X, Y, MaxWidth, SizePx: Single; Color: TMediaColor;
      Bold: Boolean = False; LineSpacing: Single = 1.55; Align: TMediaTextAlign = maLeft): Single;
    function DrawImage(const FileName: string; X, Y, W, H, R: Single): Boolean;
    procedure DrawFrame(X, Y, W, H: Single; Bits: Pointer; SrcW, SrcH: Integer; R: Single = 0);
    procedure ClearImageCache;
    procedure SaveToPng(const AFileName: string);
    function DebugInfo: string;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
    property LastError: string read FLastError;
  end;

function MediaRGB(R, G, B: Byte; A: Byte = 255): TMediaColor; inline;
function MediaAlpha(Color: TMediaColor; A: Byte): TMediaColor; inline;
function MediaMix(C1, C2: TMediaColor; Amount: Single): TMediaColor;

implementation

function ZMinF(A, B: Single): Single; inline;
begin
  if A < B then
    Result := A
  else
    Result := B;
end;

function MediaRGB(R, G, B: Byte; A: Byte): TMediaColor;
begin
  Result := (TMediaColor(A) shl 24) or (TMediaColor(R) shl 16) or (TMediaColor(G) shl 8) or TMediaColor(B);
end;

function MediaAlpha(Color: TMediaColor; A: Byte): TMediaColor;
begin
  Result := (Color and $00FFFFFF) or (TMediaColor(A) shl 24);
end;

function MediaMix(C1, C2: TMediaColor; Amount: Single): TMediaColor;
var
  R1, G1, B1, A1, R2, G2, B2, A2: Integer;
begin
  if Amount <= 0 then
    Exit(C1);
  if Amount >= 1 then
    Exit(C2);
  A1 := (C1 shr 24) and $FF;
  R1 := (C1 shr 16) and $FF;
  G1 := (C1 shr 8) and $FF;
  B1 := C1 and $FF;
  A2 := (C2 shr 24) and $FF;
  R2 := (C2 shr 16) and $FF;
  G2 := (C2 shr 8) and $FF;
  B2 := C2 and $FF;
  Result := MediaRGB(Round(R1 + (R2 - R1) * Amount), Round(G1 + (G2 - G1) * Amount),
    Round(B1 + (B2 - B1) * Amount), Round(A1 + (A2 - A1) * Amount));
end;

constructor TMediaSurface.Create;
var
  Input: TGdiplusStartupInput;
begin
  inherited Create;
  FDC := 0;
  FBitmap := 0;
  FOldBitmap := 0;
  FBits := nil;
  FGraphics := nil;
  FToken := 0;
  FGdiplusReady := False;
  FFamily := nil;
  FillChar(Input, SizeOf(Input), 0);
  Input.GdiplusVersion := 1;
  if GdiplusStartup(FToken, @Input, nil) = Ok then
    FGdiplusReady := True
  else
    FLastError := 'GDI+ startup failed';
  FDC := CreateCompatibleDC(0);
end;

destructor TMediaSurface.Destroy;
var
  I: Integer;
begin
  ClearImageCache;
  if FFamily <> nil then
    GdipDeleteFontFamily(FFamily);
  for I := 0 to High(FFonts) do
    if FFonts[I].Handle <> nil then
      GdipDeleteFont(FFonts[I].Handle);
  for I := 0 to High(FBrushes) do
    if FBrushes[I].Handle <> nil then
      GdipDeleteBrush(FBrushes[I].Handle);
  SetLength(FFonts, 0);
  SetLength(FBrushes, 0);
  ReleaseBitmap;
  if FDC <> 0 then
    DeleteDC(FDC);
  if FGdiplusReady then
    GdiplusShutdown(FToken);
  inherited Destroy;
end;

procedure TMediaSurface.ReleaseBitmap;
begin
  if FGraphics <> nil then
  begin
    GdipDeleteGraphics(FGraphics);
    FGraphics := nil;
  end;
  if FDC <> 0 then
  begin
    if FOldBitmap <> 0 then
    begin
      SelectObject(FDC, FOldBitmap);
      FOldBitmap := 0;
    end;
    if FBitmap <> 0 then
    begin
      DeleteObject(FBitmap);
      FBitmap := 0;
    end;
  end;
  FBits := nil;
  FWidth := 0;
  FHeight := 0;
end;

procedure TMediaSurface.ClearImageCache;
var
  I: Integer;
begin
  for I := 0 to High(FImages) do
    if FImages[I].Handle <> nil then
      GdipDisposeImage(FImages[I].Handle);
  SetLength(FImages, 0);
end;

function TMediaSurface.GetImage(const FileName: string): Integer;
var
  I, N: Integer;
  U: UnicodeString;
  Img: GPIMAGE;
  IW, IH: Cardinal;
begin
  Result := -1;
  for I := 0 to High(FImages) do
    if FImages[I].Path = FileName then
      Exit(I);
  U := ToWide(FileName);
  Img := nil;
  if GdipLoadImageFromFile(PWideChar(U), Img) <> Ok then
    Exit;
  GdipGetImageWidth(Img, IW);
  GdipGetImageHeight(Img, IH);
  if (IW = 0) or (IH = 0) then
  begin
    GdipDisposeImage(Img);
    Exit;
  end;
  { Keep the cache bounded: drop the oldest entry instead of leaking
    gallery thumbnails while the user browses many demos. }
  if Length(FImages) >= 48 then
  begin
    if FImages[0].Handle <> nil then
      GdipDisposeImage(FImages[0].Handle);
    for I := 1 to High(FImages) do
      FImages[I - 1] := FImages[I];
    SetLength(FImages, Length(FImages) - 1);
  end;
  N := Length(FImages);
  SetLength(FImages, N + 1);
  FImages[N].Path := FileName;
  FImages[N].Handle := Img;
  FImages[N].W := IW;
  FImages[N].H := IH;
  Result := N;
end;

procedure TMediaSurface.Resize(AWidth, AHeight: Integer);
var
  Bmi: BITMAPINFO;
begin
  if AWidth < 1 then
    AWidth := 1;
  if AHeight < 1 then
    AHeight := 1;
  if (AWidth = FWidth) and (AHeight = FHeight) and (FGraphics <> nil) then
    Exit;
  ReleaseBitmap;
  FWidth := AWidth;
  FHeight := AHeight;
  if FDC = 0 then
    FDC := CreateCompatibleDC(0);
  FillChar(Bmi, SizeOf(Bmi), 0);
  Bmi.bmiHeader.biSize := SizeOf(TBITMAPINFOHEADER);
  Bmi.bmiHeader.biWidth := FWidth;
  Bmi.bmiHeader.biHeight := -FHeight;
  Bmi.bmiHeader.biPlanes := 1;
  Bmi.bmiHeader.biBitCount := 32;
  Bmi.bmiHeader.biCompression := BI_RGB;
  FBitmap := CreateDIBSection(FDC, Bmi, DIB_RGB_COLORS, FBits, 0, 0);
  if FBitmap = 0 then
  begin
    FLastError := 'CreateDIBSection failed';
    Exit;
  end;
  FOldBitmap := SelectObject(FDC, FBitmap);
end;

procedure TMediaSurface.EnsureGraphics;
begin
  if (FGdiplusReady) and (FGraphics = nil) and (FDC <> 0) and (FWidth > 0) and (FHeight > 0) then
  begin
    if GdipCreateFromHDC(FDC, FGraphics) = Ok then
    begin
      GdipSetSmoothingMode(FGraphics, SmoothingModeAntiAlias);
      GdipSetPixelOffsetMode(FGraphics, PixelOffsetModeHighQuality);
      GdipSetInterpolationMode(FGraphics, InterpolationModeHighQualityBicubic);
      GdipSetTextRenderingHint(FGraphics, TextRenderingHintClearTypeGridFit);
    end;
  end;
end;

procedure TMediaSurface.BeginFrame;
begin
  EnsureGraphics;
  if FGraphics <> nil then
    GdipResetClip(FGraphics);
end;

procedure TMediaSurface.EndFrame(TargetDC: HDC; DestX, DestY: Integer);
begin
  if (FDC <> 0) and (TargetDC <> 0) and (FWidth > 0) and (FHeight > 0) then
    BitBlt(TargetDC, DestX, DestY, FWidth, FHeight, FDC, 0, 0, SRCCOPY);
end;

function TMediaSurface.GetFamily: GPFONTFAMILY;
var
  W: UnicodeString;
  Names: array[0..2] of string;
  I: Integer;
begin
  if FFamily <> nil then
    Exit(FFamily);
  Names[0] := 'Microsoft YaHei UI';
  Names[1] := 'Microsoft YaHei';
  Names[2] := 'Segoe UI';
  for I := 0 to High(Names) do
  begin
    W := UTF8Decode(Names[I]);
    if GdipCreateFontFamilyFromName(PWideChar(W), nil, FFamily) = Ok then
    begin
      FFamilyName := Names[I];
      Exit(FFamily);
    end;
    FFamily := nil;
  end;
  Result := nil;
end;

function TMediaSurface.GetBrush(Color: ARGB): GPBRUSH;
var
  I: Integer;
  B: GPBRUSH;
begin
  for I := 0 to High(FBrushes) do
    if FBrushes[I].Color = Color then
      Exit(FBrushes[I].Handle);
  B := nil;
  if GdipCreateSolidFill(Color, B) <> Ok then
    Exit(nil);
  I := Length(FBrushes);
  SetLength(FBrushes, I + 1);
  FBrushes[I].Color := Color;
  FBrushes[I].Handle := B;
  Result := B;
end;

function TMediaSurface.GetFont(SizePx: Single; Bold: Boolean): GPFONT;
var
  Key, I: Integer;
  F: GPFONT;
  Style: Integer;
begin
  Key := Round(SizePx * 10);
  if Bold then
    Inc(Key, 100000);
  for I := 0 to High(FFonts) do
    if FFonts[I].SizeKey = Key then
      Exit(FFonts[I].Handle);
  if GetFamily = nil then
    Exit(nil);
  if Bold then
    Style := FontStyleBold
  else
    Style := FontStyleRegular;
  F := nil;
  if GdipCreateFont(FFamily, SizePx, Style, UnitPixel, F) <> Ok then
    Exit(nil);
  I := Length(FFonts);
  SetLength(FFonts, I + 1);
  FFonts[I].SizeKey := Key;
  FFonts[I].Handle := F;
  Result := F;
end;

function TMediaSurface.ToWide(const S: string): UnicodeString;
begin
  try
    Result := UTF8Decode(S);
  except
    Result := '';
  end;
end;

function TMediaSurface.MakeRoundPath(X, Y, W, H, R: Single): GPPATH;
var
  Path: GPPATH;
  D: Single;
begin
  Path := nil;
  if GdipCreatePath(FillModeAlternate, Path) <> Ok then
    Exit(nil);
  if W <= 0 then
    W := 0.01;
  if H <= 0 then
    H := 0.01;
  if R < 0.1 then
  begin
    GdipAddPathRectangle(Path, X, Y, W, H);
    GdipClosePathFigure(Path);
    Exit(Path);
  end;
  D := ZMinF(R, ZMinF(W, H) * 0.5) * 2;
  GdipAddPathArc(Path, X, Y, D, D, 180, 90);
  GdipAddPathArc(Path, X + W - D, Y, D, D, 270, 90);
  GdipAddPathArc(Path, X + W - D, Y + H - D, D, D, 0, 90);
  GdipAddPathArc(Path, X, Y + H - D, D, D, 90, 90);
  GdipClosePathFigure(Path);
  Result := Path;
end;

function TMediaSurface.MakeFormat(Align: TMediaTextAlign; Wrap, Ellipsis: Boolean): GPSTRINGFORMAT;
var
  Fmt: GPSTRINGFORMAT;
  Flags, Trimming, A: Integer;
begin
  Fmt := nil;
  Flags := 0;
  if not Wrap then
    Flags := StringFormatFlagsNoWrap;
  if GdipCreateStringFormat(Flags, 0, Fmt) <> Ok then
    Exit(nil);
  case Align of
    maCenter: A := StringAlignmentCenter;
    maRight: A := StringAlignmentFar;
  else
    A := StringAlignmentNear;
  end;
  GdipSetStringFormatAlign(Fmt, A);
  GdipSetStringFormatLineAlign(Fmt, StringAlignmentNear);
  if Ellipsis then
    Trimming := StringTrimmingEllipsisCharacter
  else
    Trimming := StringTrimmingNone;
  GdipSetStringFormatTrimming(Fmt, Trimming);
  Result := Fmt;
end;

procedure TMediaSurface.Clear(Color: TMediaColor);
begin
  FillRect(0, 0, FWidth, FHeight, Color);
end;

procedure TMediaSurface.FillRect(X, Y, W, H: Single; Color: TMediaColor);
var
  B: GPBRUSH;
begin
  if (FGraphics = nil) or (W <= 0) or (H <= 0) then
    Exit;
  B := GetBrush(MediaAlpha(Color, (Color shr 24) and $FF));
  if B <> nil then
    GdipFillRectangle(FGraphics, B, X, Y, W, H);
end;

procedure TMediaSurface.FillGradientRect(X, Y, W, H: Single; Color1, Color2: TMediaColor; Vertical: Boolean);
var
  P1, P2: TGpPointF;
  B: GPBRUSH;
begin
  if (FGraphics = nil) or (W <= 0) or (H <= 0) then
    Exit;
  P1.X := X;
  P1.Y := Y;
  if Vertical then
  begin
    P2.X := X;
    P2.Y := Y + H;
  end
  else
  begin
    P2.X := X + W;
    P2.Y := Y;
  end;
  B := nil;
  if GdipCreateLineBrush(P1, P2, Color1, Color2, 0, B) = Ok then
  try
    GdipFillRectangle(FGraphics, B, X, Y, W, H);
  finally
    GdipDeleteBrush(B);
  end;
end;

procedure TMediaSurface.FillRoundRect(X, Y, W, H, R: Single; Color: TMediaColor);
var
  Path: GPPATH;
  B: GPBRUSH;
begin
  if (FGraphics = nil) or (W <= 0) or (H <= 0) then
    Exit;
  Path := MakeRoundPath(X, Y, W, H, R);
  if Path = nil then
    Exit;
  try
    B := GetBrush(Color);
    if B <> nil then
      GdipFillPath(FGraphics, B, Path);
  finally
    GdipDeletePath(Path);
  end;
end;

procedure TMediaSurface.FillRoundRectGradient(X, Y, W, H, R: Single; Color1, Color2: TMediaColor; Vertical: Boolean);
var
  Path: GPPATH;
  B: GPBRUSH;
  P1, P2: TGpPointF;
begin
  if (FGraphics = nil) or (W <= 0) or (H <= 0) then
    Exit;
  Path := MakeRoundPath(X, Y, W, H, R);
  if Path = nil then
    Exit;
  try
    P1.X := X;
    P1.Y := Y;
    if Vertical then
    begin
      P2.X := X;
      P2.Y := Y + H;
    end
    else
    begin
      P2.X := X + W;
      P2.Y := Y;
    end;
    B := nil;
    if GdipCreateLineBrush(P1, P2, Color1, Color2, 0, B) = Ok then
    try
      GdipFillPath(FGraphics, B, Path);
    finally
      GdipDeleteBrush(B);
    end;
  finally
    GdipDeletePath(Path);
  end;
end;

procedure TMediaSurface.StrokeRoundRect(X, Y, W, H, R: Single; Color: TMediaColor; LineWidth: Single);
var
  Path: GPPATH;
  P: GPPEN;
begin
  if (FGraphics = nil) or (W <= 0) or (H <= 0) then
    Exit;
  Path := MakeRoundPath(X, Y, W, H, R);
  if Path = nil then
    Exit;
  try
    P := nil;
    if GdipCreatePen1(Color, LineWidth, UnitPixel, P) = Ok then
    try
      GdipDrawPath(FGraphics, P, Path);
    finally
      GdipDeletePen(P);
    end;
  finally
    GdipDeletePath(Path);
  end;
end;

procedure TMediaSurface.StrokeRoundRectGradient(X, Y, W, H, R: Single; Color1, Color2: TMediaColor;
  Vertical: Boolean; LineWidth: Single);
var
  Path: GPPATH;
  P: GPPEN;
  B: GPBRUSH;
  P1, P2: TGpPointF;
begin
  if (FGraphics = nil) or (W <= 0) or (H <= 0) then
    Exit;
  Path := MakeRoundPath(X, Y, W, H, R);
  if Path = nil then
    Exit;
  try
    P1.X := X;
    P1.Y := Y;
    if Vertical then
    begin
      P2.X := X;
      P2.Y := Y + H;
    end
    else
    begin
      P2.X := X + W;
      P2.Y := Y;
    end;
    B := nil;
    P := nil;
    if (GdipCreateLineBrush(P1, P2, Color1, Color2, 0, B) = Ok) and
       (GdipCreatePen1(Color1, LineWidth, UnitPixel, P) = Ok) then
    begin
      { GdipCreatePen1 is kept for ownership simplicity; gradient pen is not
        required for the thin borders used by the UI. }
      GdipDeletePen(P);
      P := nil;
      if GdipCreatePen1(Color1, LineWidth, UnitPixel, P) = Ok then
      try
        GdipDrawPath(FGraphics, P, Path);
      finally
        GdipDeletePen(P);
      end;
    end
    else
    begin
      if P <> nil then
        GdipDeletePen(P);
    end;
    if B <> nil then
      GdipDeleteBrush(B);
  finally
    GdipDeletePath(Path);
  end;
end;

procedure TMediaSurface.FillCircle(CX, CY, R: Single; Color: TMediaColor);
var
  B: GPBRUSH;
begin
  if (FGraphics = nil) or (R <= 0) then
    Exit;
  B := GetBrush(Color);
  if B <> nil then
    GdipFillEllipse(FGraphics, B, CX - R, CY - R, R * 2, R * 2);
end;

procedure TMediaSurface.StrokeCircle(CX, CY, R: Single; Color: TMediaColor; LineWidth: Single);
var
  P: GPPEN;
begin
  if (FGraphics = nil) or (R <= 0) then
    Exit;
  P := nil;
  if GdipCreatePen1(Color, LineWidth, UnitPixel, P) = Ok then
  try
    GdipDrawEllipse(FGraphics, P, CX - R, CY - R, R * 2, R * 2);
  finally
    GdipDeletePen(P);
  end;
end;

procedure TMediaSurface.Line(X1, Y1, X2, Y2: Single; Color: TMediaColor; LineWidth: Single);
var
  P: GPPEN;
begin
  if FGraphics = nil then
    Exit;
  P := nil;
  if GdipCreatePen1(Color, LineWidth, UnitPixel, P) = Ok then
  try
    GdipDrawLine(FGraphics, P, X1, Y1, X2, Y2);
  finally
    GdipDeletePen(P);
  end;
end;

procedure TMediaSurface.Arc(CX, CY, R, StartAngle, SweepAngle: Single; Color: TMediaColor; LineWidth: Single);
var
  P: GPPEN;
begin
  if (FGraphics = nil) or (R <= 0) then
    Exit;
  P := nil;
  if GdipCreatePen1(Color, LineWidth, UnitPixel, P) = Ok then
  try
    GdipDrawArc(FGraphics, P, CX - R, CY - R, R * 2, R * 2, StartAngle, SweepAngle);
  finally
    GdipDeletePen(P);
  end;
end;

procedure TMediaSurface.StrokeLine(X1, Y1, X2, Y2: Single; Color: TMediaColor; LineWidth: Single);
begin
  Line(X1, Y1, X2, Y2, Color, LineWidth);
end;

procedure TMediaSurface.PushClipRect(X, Y, W, H: Single);
begin
  if FGraphics = nil then
    Exit;
  GdipSetClipRect(FGraphics, X, Y, W, H, CombineModeIntersect);
end;

procedure TMediaSurface.PushClipRound(X, Y, W, H, R: Single);
var
  Path: GPPATH;
begin
  if FGraphics = nil then
    Exit;
  Path := MakeRoundPath(X, Y, W, H, R);
  if Path <> nil then
  try
    GdipSetClipPath(FGraphics, Path, CombineModeIntersect);
  finally
    GdipDeletePath(Path);
  end;
end;

procedure TMediaSurface.ResetClip;
begin
  if FGraphics <> nil then
    GdipResetClip(FGraphics);
end;

function TMediaSurface.TextWidth(const S: string; SizePx: Single; Bold: Boolean): Single;
var
  W: UnicodeString;
  F: GPFONT;
  Fmt: GPSTRINGFORMAT;
  R, Box: TGpRectF;
  N: Integer;
begin
  Result := 0;
  if (FGraphics = nil) or (S = '') then
    Exit;
  W := ToWide(S);
  F := GetFont(SizePx, Bold);
  if F = nil then
    Exit;
  Fmt := MakeFormat(maLeft, False, False);
  if Fmt = nil then
    Exit;
  try
    R.X := 0;
    R.Y := 0;
    R.Width := 10000;
    R.Height := SizePx * 2.2 + 4;
    N := Length(W);
    if GdipMeasureString(FGraphics, PWideChar(W), N, F, R, Fmt, Box, nil, nil) = Ok then
      Result := Box.Width;
  finally
    GdipDeleteStringFormat(Fmt);
  end;
end;

function TMediaSurface.LineHeight(SizePx: Single): Single;
begin
  Result := SizePx * 1.55;
end;

function TMediaSurface.MeasureWrapped(const S: string; MaxWidth, SizePx: Single; Bold: Boolean; LineSpacing: Single): Single;
var
  W: UnicodeString;
  F: GPFONT;
  Fmt: GPSTRINGFORMAT;
  R, Box: TGpRectF;
  N: Integer;
begin
  if Trim(S) = '' then
    Exit(LineHeight(SizePx) * 0.45);
  if FGraphics = nil then
    Exit(LineHeight(SizePx));
  W := ToWide(S);
  F := GetFont(SizePx, Bold);
  if F = nil then
    Exit(LineHeight(SizePx));
  Fmt := MakeFormat(maLeft, True, False);
  if Fmt = nil then
    Exit(LineHeight(SizePx));
  try
    R.X := 0;
    R.Y := 0;
    R.Width := MaxWidth;
    R.Height := 10000;
    N := Length(W);
    Box.X := 0;
    Box.Y := 0;
    Box.Width := 0;
    Box.Height := 0;
    if GdipMeasureString(FGraphics, PWideChar(W), N, F, R, Fmt, Box, nil, nil) = Ok then
      Result := Box.Height * (LineSpacing / 1.33) + 2
    else
      Result := LineHeight(SizePx);
  finally
    GdipDeleteStringFormat(Fmt);
  end;
end;

procedure TMediaSurface.Text(const S: string; X, Y, MaxWidth, SizePx: Single; Color: TMediaColor;
  Bold: Boolean; Align: TMediaTextAlign; Ellipsis: Boolean);
var
  W: UnicodeString;
  F: GPFONT;
  Fmt: GPSTRINGFORMAT;
  R: TGpRectF;
  B: GPBRUSH;
  N: Integer;
  DrawW: Single;
begin
  if (FGraphics = nil) or (S = '') then
    Exit;
  W := ToWide(S);
  if W = '' then
    Exit;
  F := GetFont(SizePx, Bold);
  if F = nil then
    Exit;
  B := GetBrush(Color);
  if B = nil then
    Exit;
  Fmt := MakeFormat(Align, False, Ellipsis);
  if Fmt = nil then
    Exit;
  try
    if MaxWidth <= 0 then
      DrawW := 10000
    else
      DrawW := MaxWidth;
    R.X := X;
    R.Y := Y - SizePx * 0.10;
    R.Width := DrawW;
    R.Height := SizePx * 2.2 + 4;
    N := Length(W);
    GdipDrawString(FGraphics, PWideChar(W), N, F, R, Fmt, B);
  finally
    GdipDeleteStringFormat(Fmt);
  end;
end;

function TMediaSurface.Paragraph(const S: string; X, Y, MaxWidth, SizePx: Single; Color: TMediaColor;
  Bold: Boolean; LineSpacing: Single; Align: TMediaTextAlign): Single;
var
  W: UnicodeString;
  F: GPFONT;
  Fmt: GPSTRINGFORMAT;
  R: TGpRectF;
  B: GPBRUSH;
  N: Integer;
  H: Single;
begin
  H := MeasureWrapped(S, MaxWidth, SizePx, Bold, LineSpacing);
  if (FGraphics = nil) or (Trim(S) = '') then
    Exit(Y + H);
  W := ToWide(S);
  F := GetFont(SizePx, Bold);
  B := GetBrush(Color);
  if (F = nil) or (B = nil) then
    Exit(Y + H);
  Fmt := MakeFormat(Align, True, False);
  if Fmt = nil then
    Exit(Y + H);
  try
    R.X := X;
    R.Y := Y - SizePx * 0.10;
    R.Width := MaxWidth;
    R.Height := H + SizePx * 0.8 + 8;
    N := Length(W);
    GdipDrawString(FGraphics, PWideChar(W), N, F, R, Fmt, B);
  finally
    GdipDeleteStringFormat(Fmt);
  end;
  Result := Y + H;
end;

function TMediaSurface.DrawImage(const FileName: string; X, Y, W, H, R: Single): Boolean;
var
  F: string;
  Idx: Integer;
  Img: GPIMAGE;
  FImageW, FImageH: Integer;
  SrcX, SrcY, SrcW, SrcH: Single;
  DestAspect, SrcAspect: Single;
  Path: GPPATH;
begin
  Result := False;
  if (FGraphics = nil) or (W <= 0) or (H <= 0) then
    Exit;
  F := Trim(FileName);
  if (F = '') or (not FileExists(F)) then
    Exit;
  Idx := GetImage(F);
  if Idx < 0 then
    Exit;
  Img := FImages[Idx].Handle;
  FImageW := FImages[Idx].W;
  FImageH := FImages[Idx].H;
  if (FImageW <= 0) or (FImageH <= 0) then
    Exit;
  DestAspect := W / H;
  SrcAspect := FImageW / FImageH;
  SrcX := 0;
  SrcY := 0;
  SrcW := FImageW;
  SrcH := FImageH;
  if SrcAspect > DestAspect then
  begin
    SrcW := FImageH * DestAspect;
    SrcX := (FImageW - SrcW) / 2;
  end
  else
  begin
    SrcH := FImageW / DestAspect;
    SrcY := (FImageH - SrcH) / 2;
  end;
  if R > 0.1 then
  begin
    Path := MakeRoundPath(X, Y, W, H, R);
    if Path = nil then
      Exit;
    try
      GdipSetClipPath(FGraphics, Path, CombineModeIntersect);
      Result := GdipDrawImageRectRect(FGraphics, Img, X, Y, W, H, SrcX, SrcY, SrcW, SrcH,
        UnitPixel, nil, nil, nil) = Ok;
      GdipResetClip(FGraphics);
    finally
      GdipDeletePath(Path);
    end;
  end
  else
  begin
    GdipSetClipRect(FGraphics, X, Y, W, H, CombineModeIntersect);
    Result := GdipDrawImageRectRect(FGraphics, Img, X, Y, W, H, SrcX, SrcY, SrcW, SrcH,
      UnitPixel, nil, nil, nil) = Ok;
    GdipResetClip(FGraphics);
  end;
end;

procedure TMediaSurface.SaveToPng(const AFileName: string);
var
  Bmp: Graphics.TBitmap;
  Png: TPortableNetworkGraphic;
  Src, Dst: PByte;
  X, Y: Integer;
begin
  if (FDC = 0) or (FWidth <= 0) or (FHeight <= 0) or (FBits = nil) then
    Exit;
  Bmp := Graphics.TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(FWidth, FHeight);
    Src := PByte(FBits);
    for Y := 0 to FHeight - 1 do
    begin
      Dst := Bmp.ScanLine[Y];
      Move(Src^, Dst^, FWidth * 4);
      for X := 0 to FWidth - 1 do
        Dst[X * 4 + 3] := 255;
      Inc(Src, FWidth * 4);
    end;
    Png := TPortableNetworkGraphic.Create;
    try
      Png.Assign(Bmp);
      Png.SaveToFile(AFileName);
    finally
      Png.Free;
    end;
  finally
    Bmp.Free;
  end;
end;

function TMediaSurface.DebugInfo: string;
var
  px: DWORD;
begin
  px := 0;
  try
    if FBits <> nil then px := PDWORD(FBits)^;
  except
  end;
  Result := Format('gdi=%d gfx=%d dc=%d bmp=%d w=%d h=%d px=%8.8x err=%s',
    [Ord(FGdiplusReady), Ord(FGraphics <> nil), FDC, FBitmap, FWidth, FHeight, px, FLastError]);
end;

procedure TMediaSurface.DrawFrame(X, Y, W, H: Single; Bits: Pointer; SrcW, SrcH: Integer; R: Single);
var
  Buf, Src: PByte;
  Img: GPIMAGE;
  I, N: Integer;
  Tmp: Byte;
  Path: GPPATH;
begin
  if (FGraphics = nil) or (Bits = nil) or (SrcW <= 0) or (SrcH <= 0) or (W <= 0) or (H <= 0) then
    Exit;
  N := SrcW * SrcH * 4;
  GetMem(Buf, N);
  try
    Src := PByte(Bits);
    CopyMemory(Buf, Src, N);
    { TMRaster stores R,G,B,A bytes; GDI+ 32bppARGB expects B,G,R,A. }
    for I := 0 to SrcW * SrcH - 1 do
    begin
      Tmp := Buf[I * 4];
      Buf[I * 4] := Buf[I * 4 + 2];
      Buf[I * 4 + 2] := Tmp;
      Buf[I * 4 + 3] := 255;
    end;
    Img := nil;
    if GdipCreateBitmapFromScan0(SrcW, SrcH, SrcW * 4, $26200A, Buf, Img) <> Ok then
      Exit;
    try
      if R > 0.1 then
      begin
        Path := MakeRoundPath(X, Y, W, H, R);
        if Path <> nil then
        begin
          try
            GdipSetClipPath(FGraphics, Path, CombineModeReplace);
            GdipDrawImageRectRect(FGraphics, Img, X, Y, W, H, 0, 0, SrcW, SrcH,
              UnitPixel, nil, nil, nil);
          finally
            GdipDeletePath(Path);
            GdipResetClip(FGraphics);
          end;
        end;
      end
      else
        GdipDrawImageRectRect(FGraphics, Img, X, Y, W, H, 0, 0, SrcW, SrcH,
          UnitPixel, nil, nil, nil);
    finally
      GdipDisposeImage(Img);
    end;
  finally
    FreeMem(Buf);
  end;
end;

end.
