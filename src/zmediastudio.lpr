program zmediastudio;

{ Z-MediaStudio - Z-MediaKit desktop tool + native MCP API.
  GUI (LCL, .lfm + .pas) for humans; CLI/MCP modes for automation and
  Z-AgentHub agents. See docs/mcp-api.md. }

{$mode objfpc}{$H+}

{$IFDEF MSWINDOWS}{$R zmediastudio.res}{$ENDIF}

uses
  Interfaces, Forms, SysUtils, Classes,
  MediaKitStudio.Cli, MediaKitStudio.ProcessBus, MediaKitStudio.Main;

var
  code: Integer;
  E: Exception;
  L: TStringList;
begin
  StudioConfigureFromCommandLine;
  if WantsCli then
  begin
    code := RunCli;
    Halt(code);
  end;
  try
    Application.Scaled := True;
    RequireDerivedFormResource := True;
    Application.Initialize;
    Application.Title := 'Z-MediaStudio';
    Application.CreateForm(TMediaKitStudioMainForm, ZMediaStudioMainForm);
    Application.Run;
  except
    on E: Exception do
    begin
      try
        L := TStringList.Create;
        try
          L.Add(E.ClassName + ': ' + E.Message);
          L.SaveToFile(ExtractFilePath(ParamStr(0)) + 'zmediastudio.err.txt');
        finally
          L.Free;
        end;
      except
      end;
      raise;
    end;
  end;
end.