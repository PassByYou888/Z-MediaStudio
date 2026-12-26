unit MediaKitStudio.ConsoleIO;

{ Raw UTF-8 console output for CLI modes of the GUI-subsystem executable. }

{$mode objfpc}{$H+}

interface

procedure ConOut(const S: string);
procedure ConOutLn(const S: string);
procedure ConErrLn(const S: string);

implementation

uses
  SysUtils
  {$IFDEF MSWINDOWS}, Windows{$ENDIF};

{$IFDEF MSWINDOWS}
procedure WriteRawHandle(AHandle: THandle; const S: string);
var
  data: RawByteString;
  n: DWORD;
begin
  if (AHandle = INVALID_HANDLE_VALUE) or (AHandle = 0) then
    Exit;
  data := RawByteString(S);
  if Length(data) = 0 then
    Exit;
  WriteFile(AHandle, data[1], Length(data), n, nil);
end;
{$ENDIF}

procedure ConOut(const S: string);
begin
  {$IFDEF MSWINDOWS}
  WriteRawHandle(GetStdHandle(STD_OUTPUT_HANDLE), S);
  {$ELSE}
  Write(S);
  {$ENDIF}
end;

procedure ConOutLn(const S: string);
begin
  ConOut(S + #10);
end;

procedure ConErrLn(const S: string);
begin
  {$IFDEF MSWINDOWS}
  WriteRawHandle(GetStdHandle(STD_ERROR_HANDLE), S + #10);
  {$ELSE}
  WriteLn(StdErr, S);
  {$ENDIF}
end;

end.