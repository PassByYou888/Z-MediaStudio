program zmediastudio;

{ Z-MediaStudio - Z-MediaKit desktop tool + native MCP API.
  GUI (LCL, .lfm + .pas) for humans; CLI/MCP modes for automation and
  Z-AgentHub agents. See docs/mcp-api.md. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, SysUtils,
  MediaKitStudio.Cli, MediaKitStudio.Main, MediaKitStudio.About;

var
  code: Integer;
begin
  if WantsCli then
  begin
    code := RunCli;
    Halt(code);
  end;
  Application.Scaled := False;
  Application.Initialize;
  Application.Title := 'Z-MediaStudio';
  Application.CreateForm(TMediaKitStudioMainForm, ZMediaStudioMainForm);
  Application.Run;
end.