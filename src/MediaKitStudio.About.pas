unit MediaKitStudio.About;

{ About dialog for Z-MediaStudio. Standard LCL controls only; colors come
  from MediaKitStudio.Theme. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls,
  MediaKitStudio.Theme;

type
  TMediaKitStudioAboutForm = class(TForm)
    LblAboutTitle: TLabel;
    LblAboutVersion: TLabel;
    LblAboutDesc: TLabel;
    LblAboutFeatures: TLabel;
    LblAboutLinks: TLabel;
    BtnAboutClose: TButton;
    procedure FormCreate(Sender: TObject);
    procedure BtnAboutCloseClick(Sender: TObject);
  private
    procedure ApplyTheme;
  public
    procedure ApplyThemeFor(ALight: Boolean);
  end;

var
  AboutForm: TMediaKitStudioAboutForm;

implementation

{$R *.lfm}

procedure TMediaKitStudioAboutForm.ApplyTheme;
begin
  Color := GZPalette.Bg;
  LblAboutTitle.Font.Color := GZPalette.Accent;
  LblAboutVersion.Font.Color := GZPalette.Muted;
  LblAboutDesc.Font.Color := GZPalette.Text;
  LblAboutFeatures.Font.Color := GZPalette.Text;
  LblAboutLinks.Font.Color := GZPalette.Muted;
end;

procedure TMediaKitStudioAboutForm.ApplyThemeFor(ALight: Boolean);
begin
  SetZTheme(ALight);
  ApplyTheme;
end;

procedure TMediaKitStudioAboutForm.FormCreate(Sender: TObject);
begin
  ApplyTheme;
end;

procedure TMediaKitStudioAboutForm.BtnAboutCloseClick(Sender: TObject);
begin
  Close;
end;

end.