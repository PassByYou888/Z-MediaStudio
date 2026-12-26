unit MediaKitStudio.Cli;

{ Command-line modes for zmediastudio.exe:
    --help / --version
    --smoke                       in-process self test (core + MCP dispatch + HTTP loopback)
    --mcp-http [--mcp-host=..] [--mcp-port=..] [--mcp-token=..] [--run-ms=..]
    --mcp-stdio                   newline-delimited JSON-RPC on stdin/stdout
    --probe=<file>
    --format-center [--filter=..]
    --mux --video=.. --audio=.. --out=.. --format=mp4|mkv|flac [--fps=30/1] [--audio-codec=auto]
    --demux --in=.. [--out-video=..] [--out-audio=..]
    --transcode --in=.. --out=.. --codec=mp3|aac|flac|opus [--container=auto] [--rate=N] [--channels=N] [--bitrate=N]
    --gen-demo --out=.. [--format=mp4] [--vcodec=h264] [--acodec=aac] [--width=160] [--height=120] [--frames=30] [--fps=30] [--qparam=28] }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes;

function HasArg(const AName: string): Boolean;
function ArgValue(const AName, ADef: string): string;
function WantsCli: Boolean;
function RunCli: Integer;

implementation

uses
  fpjson, jsonparser, ssockets,
  MediaKitStudio.Core, MediaKitStudio.Mcp, MediaKitStudio.ConsoleIO;

function HasArg(const AName: string): Boolean;
var
  i: Integer;
  s: string;
begin
  Result := False;
  for i := 1 to ParamCount do
  begin
    s := ParamStr(i);
    if (s = AName) or (Copy(s, 1, Length(AName) + 1) = AName + '=') then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

function ArgValue(const AName, ADef: string): string;
var
  i: Integer;
  s: string;
begin
  Result := ADef;
  for i := 1 to ParamCount do
  begin
    s := ParamStr(i);
    if s = AName then
    begin
      Result := '';
      Exit;
    end;
    if Copy(s, 1, Length(AName) + 1) = AName + '=' then
    begin
      Result := Copy(s, Length(AName) + 2, MaxInt);
      Exit;
    end;
  end;
end;

function WantsCli: Boolean;
begin
  Result := HasArg('--help') or HasArg('-h') or HasArg('--version') or
    HasArg('--smoke') or HasArg('--mcp-stdio') or HasArg('--mcp-http') or
    HasArg('--probe') or HasArg('--format-center') or HasArg('--mux') or
    HasArg('--demux') or HasArg('--transcode') or HasArg('--gen-demo');
end;

function UsageText: string;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    L.Add('Z-MediaStudio - Z-MediaKit desktop tool + native MCP API');
    L.Add('');
    L.Add('GUI:        zmediastudio.exe [--theme=light|dark] [--demo-shot=<png>] [--shot-tab=0..3] [--ui-smoke]');
    L.Add('');
    L.Add('CLI modes:');
    L.Add('  --help | --version');
    L.Add('  --smoke');
    L.Add('  --probe=<file>');
    L.Add('  --format-center [--filter=<kw>]');
    L.Add('  --mux --video=<h264/h265 annexb> --audio=<raw audio> --out=<file> --format=mp4|mkv|flac [--fps=30/1] [--audio-codec=auto]');
    L.Add('  --demux --in=<container> [--out-video=<annexb>] [--out-audio=<raw>]');
    L.Add('  --transcode --in=<audio> --out=<file> --codec=mp3|aac|flac|opus [--container=auto] [--rate=N] [--channels=N] [--bitrate=N]');
    L.Add('  --gen-demo --out=<file> [--format=mp4] [--vcodec=h264|h265|none] [--acodec=aac|mp3|flac|opus|none] [--width=160] [--height=120] [--frames=30] [--fps=30] [--qparam=28]');
    L.Add('  --mcp-http [--mcp-host=127.0.0.1] [--mcp-port=19921] [--mcp-token=<token>] [--run-ms=0]');
    L.Add('  --mcp-stdio');
    Result := L.Text;
  finally
    L.Free;
  end;
end;

procedure PrintOutcome(const R: TStudioOutcome);
begin
  ConOutLn(R.Summary);
  if R.Detail <> '' then
    ConOutLn(R.Detail);
end;

function JsonEscape(const S: string): string;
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

function JsonStr(const S: string): string;
begin
  Result := '"' + JsonEscape(S) + '"';
end;

function CompactJson(const S: string): string;
begin
  Result := StringReplace(S, ' ', '', [rfReplaceAll]);
end;

function HasJson(const AFrag, AResp: string): Boolean;
begin
  Result := Pos(AFrag, CompactJson(AResp)) > 0;
end;

function RawHttpRequest(APort: Integer; const AMethod, APath: string;
  const AAuth, ABody: string; out AStatus: Integer; out AResp: string): Boolean;
var
  sock: ssockets.TInetSocket;
  req, raw: RawByteString;
  buf: array[0..4095] of Byte;
  n, sent, total, i, hdrEnd: Integer;
  head: string;
begin
  Result := False;
  AStatus := 0;
  AResp := '';
  sock := nil;
  raw := '';
  try
    sock := ssockets.TInetSocket.Create('127.0.0.1', Word(APort), 4000);
    try
      sock.IOTimeout := 6000;
      req := AMethod + ' ' + APath + ' HTTP/1.0' + #13#10 +
        'Host: 127.0.0.1:' + IntToStr(APort) + #13#10 +
        'Connection: close' + #13#10 +
        'Accept: */*' + #13#10;
      if AAuth <> '' then
        req := req + 'Authorization: ' + AAuth + #13#10;
      if AMethod = 'POST' then
        req := req + 'Content-Type: application/json' + #13#10 +
          'Content-Length: ' + IntToStr(Length(ABody)) + #13#10;
      req := req + #13#10 + ABody;
      total := Length(req);
      sent := 0;
      while sent < total do
      begin
        n := sock.Write(req[sent + 1], total - sent);
        if n <= 0 then
          Break;
        Inc(sent, n);
      end;
      repeat
        n := sock.Read(buf[0], SizeOf(buf));
        if n > 0 then
        begin
          i := Length(raw);
          SetLength(raw, i + n);
          Move(buf[0], raw[i + 1], n);
        end;
      until n <= 0;
    finally
      sock.Free;
    end;
  except
    on E: Exception do
    begin
      { keep whatever partial response was received }
    end;
  end;
  if Length(raw) = 0 then
    Exit;
  head := string(raw);
  if Copy(head, 1, 5) <> 'HTTP/' then
    Exit;
  i := Pos(' ', head);
  AStatus := StrToIntDef(Copy(head, i + 1, 3), 0);
  hdrEnd := Pos(#13#10#13#10, head);
  if hdrEnd > 0 then
    AResp := Copy(head, hdrEnd + 4, MaxInt)
  else
    AResp := '';
  Result := True;
end;

function RunHttpLoopbackCheck(ACore: TStudioMcpCore; const AHost: string): Boolean;
var
  port: Integer;
  srv: TStudioMcpHttpServer;
  token, resp, cj: string;
  code: Integer;
  ok: Boolean;
begin
  Result := False;
  port := 21000 + Random(2000);
  token := 'smoke-token-7f3a';
  srv := TStudioMcpHttpServer.Create(ACore, AHost, port, token, '/mcp');
  try
    if not srv.Start then
      Exit;
    try
      { health }
      resp := '';
      RawHttpRequest(srv.Port, 'GET', '/health', '', '', code, resp);
      cj := CompactJson(resp);
      ok := (code = 200) and (Pos('"ok":true', cj) > 0) and (Pos('"tools":7', cj) > 0);
      { unauthorized }
      RawHttpRequest(srv.Port, 'POST', '/mcp', '',
        '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}', code, resp);
      ok := ok and (code = 401);
      { authorized initialize }
      RawHttpRequest(srv.Port, 'POST', '/mcp', 'Bearer ' + token,
        '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"smoke","version":"1"}}}',
        code, resp);
      ok := ok and (code = 200) and (Pos('zmediastudio-mcp', resp) > 0);
      { tools/call ping }
      RawHttpRequest(srv.Port, 'POST', '/mcp', 'Bearer ' + token,
        '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"mediakit_ping","arguments":{}}}',
        code, resp);
      ok := ok and (code = 200) and HasJson('"isError":false', resp);
      Result := ok;
    finally
      srv.Stop;
    end;
  finally
    srv.Free;
  end;
end;

{ -------------------------------------------------------------------------- }
{ smoke                                                                      }
{ -------------------------------------------------------------------------- }

type
  TSmoke = class
  private
    FPass: Integer;
    FFail: Integer;
    FFailLines: TStringList;
    procedure Check(const AName: string; AOk: Boolean; const AInfo: string = '');
  public
    constructor Create;
    destructor Destroy; override;
    function Run: Integer;
  end;

constructor TSmoke.Create;
begin
  inherited Create;
  FPass := 0;
  FFail := 0;
  FFailLines := TStringList.Create;
end;

destructor TSmoke.Destroy;
begin
  FFailLines.Free;
  inherited Destroy;
end;

procedure TSmoke.Check(const AName: string; AOk: Boolean; const AInfo: string);
var
  line: string;
begin
  if AOk then
  begin
    Inc(FPass);
    line := 'PASS  ' + AName;
    if AInfo <> '' then
      line := line + '  [' + AInfo + ']';
    ConOutLn(line);
  end
  else
  begin
    Inc(FFail);
    line := 'FAIL  ' + AName;
    if AInfo <> '' then
      line := line + '  [' + AInfo + ']';
    ConOutLn(line);
    FFailLines.Add(AName + ' ' + AInfo);
  end;
end;

procedure WriteTestWav(const AFileName: string; ASampleRate, AChannels, ASeconds: Integer);
var
  fs: TFileStream;
  i, ch, frames, dataBytes: Integer;
  b4: array[0..3] of Byte;
  b2: array[0..1] of Byte;
  pcm: SmallInt;
  v: Double;

  procedure Put4(const S: AnsiString);
  begin
    fs.WriteBuffer(S[1], 4);
  end;

  procedure PutLE32(AV: LongWord);
  begin
    b4[0] := Byte(AV and $FF);
    b4[1] := Byte((AV shr 8) and $FF);
    b4[2] := Byte((AV shr 16) and $FF);
    b4[3] := Byte((AV shr 24) and $FF);
    fs.WriteBuffer(b4, 4);
  end;

  procedure PutLE16(AV: Word);
  begin
    b2[0] := Byte(AV and $FF);
    b2[1] := Byte((AV shr 8) and $FF);
    fs.WriteBuffer(b2, 2);
  end;

begin
  frames := ASampleRate * ASeconds;
  dataBytes := frames * AChannels * 2;
  fs := TFileStream.Create(AFileName, fmCreate);
  try
    Put4('RIFF');
    PutLE32(36 + LongWord(dataBytes));
    Put4('WAVE');
    Put4('fmt ');
    PutLE32(16);
    PutLE16(1);
    PutLE16(Word(AChannels));
    PutLE32(LongWord(ASampleRate));
    PutLE32(LongWord(ASampleRate * AChannels * 2));
    PutLE16(Word(AChannels * 2));
    PutLE16(16);
    Put4('data');
    PutLE32(LongWord(dataBytes));
    for i := 0 to frames - 1 do
    begin
      v := 0.25 * Sin(2 * Pi * 440.0 * i / ASampleRate);
      pcm := Round(v * 32767);
      for ch := 0 to AChannels - 1 do
        fs.WriteBuffer(pcm, 2);
    end;
  finally
    fs.Free;
  end;
end;

function FcCount: Integer;
var
  rows: TStringList;
begin
  rows := TStringList.Create;
  try
    CollectFormatCenterRows(rows);
    Result := rows.Count;
  finally
    rows.Free;
  end;
end;

function TSmoke.Run: Integer;
var
  dir, demo, rawV, rawA, mkvBack, flacIn, mp3Out, opusOut, wavIn, aacOut: string;
  res: TStudioOutcome;
  core: TStudioMcpCore;
  resp: string;
  d: TJSONData;
  ok: Boolean;
  tools: TJSONArray;
  i: Integer;
begin
  dir := IncludeTrailingPathDelimiter(GetTempDir) + 'zms_smoke_' +
    FormatDateTime('yyyymmdd_hhnnss', Now);
  ForceDirectories(dir);
  demo := dir + 'demo.mp4';
  rawV := dir + 'demo.h264';
  rawA := dir + 'demo.aac';
  mkvBack := dir + 'remux.mkv';
  flacIn := dir + 'tone.flac';
  mp3Out := dir + 'tone_mp3.mp4';
  opusOut := dir + 'tone_opus.mkv';
  wavIn := dir + 'tone.wav';
  aacOut := dir + 'wav2aac.mp4';

  OpGenerateDemo(demo, 'mp4', 'h264', 'aac', 96, 64, 12, 30, 28, res);
  Check('gen-demo mp4 h264+aac', res.Ok and FileExists(demo), res.Summary);

  OpProbe(demo, res);
  Check('probe demo.mp4 tracks=2 + H264/AAC', res.Ok and
    (Pos('tracks=2', res.Detail) > 0) and (Pos('H.264', res.Detail) > 0) and
    (Pos('AAC', res.Detail) > 0), res.Summary);

  OpFormatCenter(res, '');
  Check('format-center count=' + IntToStr(FcCount), res.Ok and
    (FcCount >= 10) and (Pos('MP4', res.Detail) > 0), res.Summary);

  OpDemux(demo, rawV, rawA, res);
  Check('demux demo.mp4 -> h264 + adts aac', res.Ok and FileExists(rawV) and
    FileExists(rawA) and (FileSizeOf(rawV) > 0) and (FileSizeOf(rawA) > 0), res.Summary);

  OpMuxRaw(rawV, rawA, mkvBack, 'mkv', 30, 1, 'auto', res);
  OpProbe(mkvBack, res);
  Check('mux raw -> mkv + probe container=MKV tracks=2', res.Ok and
    (Pos('container=MKV', res.Detail) > 0) and (Pos('tracks=2', res.Detail) > 0), res.Summary);

  OpGenerateDemo(flacIn, 'flac', 'none', 'flac', 0, 0, 30, 30, 0, res);
  Check('gen-demo flac audio-only', res.Ok and FileExists(flacIn), res.Summary);
  OpTranscodeAudio(flacIn, mp3Out, 'mp3', 'mp4', 0, 0, 0, res);
  Check('transcode flac -> mp3/mp4', res.Ok and FileExists(mp3Out) and
    (FileSizeOf(mp3Out) > 0), res.Summary);

  OpTranscodeAudio(flacIn, opusOut, 'opus', 'auto', 0, 0, 0, res);
  Check('transcode flac -> opus/mkv', res.Ok and FileExists(opusOut) and
    (FileSizeOf(opusOut) > 0), res.Summary);

  WriteTestWav(wavIn, 16000, 1, 1);
  OpTranscodeAudio(wavIn, aacOut, 'aac', 'mp4', 0, 0, 0, res);
  OpProbe(aacOut, res);
  Check('transcode wav -> aac/mp4 + probe tracks=1', res.Ok and
    (Pos('tracks=1', res.Detail) > 0) and (Pos('AAC', res.Detail) > 0), res.Summary);

  OpTranscodeAudio(mp3Out, dir + 'chain_aac.mkv', 'aac', 'mkv', 44100, 2, 128, res);
  Check('transcode container audio track -> aac/mkv', res.Ok and
    (FileSizeOf(dir + 'chain_aac.mkv') > 0), res.Summary);

  OpProbe(dir + 'no_such_file.bin', res);
  Check('probe missing file -> friendly error', (not res.Ok) and
    (Pos('不存在', res.Summary) > 0), res.Summary);

  core := TStudioMcpCore.Create;
  try
    resp := core.HandleJsonText('{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"smoke","version":"1"}}}');
    Check('mcp initialize', (Pos('zmediastudio-mcp', resp) > 0) and
      (Pos('2025-06-18', resp) > 0), Copy(resp, 1, 120));

    resp := core.HandleJsonText('{"jsonrpc":"2.0","method":"notifications/initialized","params":{}}');
    Check('mcp notification -> empty response', resp = '', resp);

    resp := core.HandleJsonText('{"jsonrpc":"2.0","id":2,"method":"tools/list"}');
    ok := False;
    d := nil;
    try
      d := GetJSON(resp);
      if (d is TJSONObject) and (TJSONObject(d).Find('result') is TJSONObject) then
      begin
        tools := nil;
        with TJSONObject(TJSONObject(d).Find('result')) do
          if Find('tools') is TJSONArray then
            tools := TJSONArray(Find('tools'));
        ok := (tools <> nil) and (tools.Count = MCP_TOOL_COUNT);
      end;
    finally
      d.Free;
    end;
    Check('mcp tools/list 7 tools', ok, Copy(resp, 1, 120));

    resp := core.HandleJsonText('{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"mediakit_ping","arguments":{}}}');
    ok := HasJson('"isError":false', resp) and (Pos('Z-MediaStudio', resp) > 0);
    Check('mcp tools/call mediakit_ping', ok, Copy(resp, 1, 120));

    resp := core.HandleJsonText('{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"mediakit_probe","arguments":{"path":' + JsonStr(demo) + '}}}');
    ok := HasJson('"isError":false', resp) and (Pos('tracks=2', resp) > 0);
    Check('mcp tools/call mediakit_probe', ok, Copy(resp, 1, 140));

    resp := core.HandleJsonText('{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"mediakit_generate_demo","arguments":{"output_path":' + JsonStr(dir + 'mcp_demo.mp4') + ',"frames":6,"width":64,"height":48}}}');
    ok := HasJson('"isError":false', resp) and FileExists(dir + 'mcp_demo.mp4');
    Check('mcp tools/call mediakit_generate_demo', ok, Copy(resp, 1, 140));

    resp := core.HandleJsonText('{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"no_such_tool","arguments":{}}}');
    Check('mcp unknown tool -> isError true', HasJson('"isError":true', resp), Copy(resp, 1, 100));

    resp := core.HandleJsonText('{"jsonrpc":"2.0","id":7,"method":"no/such"');
    Check('mcp malformed JSON -> -32700', Pos('-32700', resp) > 0, Copy(resp, 1, 100));

    resp := core.HandleJsonText('{"jsonrpc":"2.0","id":8,"method":"no/such"}');
    Check('mcp unknown method -> -32601', Pos('-32601', resp) > 0, Copy(resp, 1, 100));

    ok := RunHttpLoopbackCheck(core, '127.0.0.1');
    Check('mcp http loopback: /health + 401 + initialize + tools/call', ok, '127.0.0.1');
  finally
    core.Free;
  end;

  ConOutLn('');
  ConOutLn(Format('checks=%d failed=%d', [FPass + FFail, FFail]));
  if FFail = 0 then
  begin
    ConOutLn('RESULT: PASS');
    Result := 0;
  end
  else
  begin
    ConOutLn('RESULT: FAIL');
    for i := 0 to FFailLines.Count - 1 do
      ConOutLn('  - ' + FFailLines[i]);
    Result := 1;
  end;
  try
    DeleteFile(demo); DeleteFile(rawV); DeleteFile(rawA); DeleteFile(mkvBack);
    DeleteFile(flacIn); DeleteFile(mp3Out); DeleteFile(opusOut); DeleteFile(wavIn);
    DeleteFile(aacOut); DeleteFile(dir + 'chain_aac.mkv'); DeleteFile(dir + 'mcp_demo.mp4');
    RemoveDir(dir);
  except
  end;
end;

{ -------------------------------------------------------------------------- }
{ RunCli                                                                     }
{ -------------------------------------------------------------------------- }

function RunCli: Integer;
var
  res: TStudioOutcome;
  core: TStudioMcpCore;
  srv: TStudioMcpHttpServer;
  host, token, fpsStr: string;
  port, fpsNum, fpsDen, runMs, p: Integer;
  startTick: QWord;
  smoke: TSmoke;
begin
  Randomize;
  Result := 0;
  if HasArg('--help') or HasArg('-h') then
  begin
    ConOut(UsageText);
    Exit(0);
  end;
  if HasArg('--version') then
  begin
    ConOutLn(StudioBuildInfo);
    Exit(0);
  end;
  if HasArg('--smoke') then
  begin
    smoke := TSmoke.Create;
    try
      Result := smoke.Run;
    finally
      smoke.Free;
    end;
    Exit;
  end;
  if HasArg('--mcp-stdio') then
  begin
    core := TStudioMcpCore.Create;
    try
      Result := McpServeStdio(core);
    finally
      core.Free;
    end;
    Exit;
  end;
  if HasArg('--mcp-http') then
  begin
    host := ArgValue('--mcp-host', '127.0.0.1');
    port := StrToIntDef(ArgValue('--mcp-port', '19921'), 19921);
    token := ArgValue('--mcp-token', '');
    runMs := StrToIntDef(ArgValue('--run-ms', '0'), 0);
    core := TStudioMcpCore.Create;
    srv := TStudioMcpHttpServer.Create(core, host, port, token, '/mcp');
    try
      if not srv.Start then
      begin
        ConErrLn('Z-MediaStudio MCP HTTP server failed: ' + srv.LastError);
        Exit(1);
      end;
      ConErrLn('[ready] Z-MediaStudio MCP http=' + srv.Url + ' health=' + srv.HealthUrl);
      startTick := GetTickCount64;
      while srv.Started do
      begin
        Sleep(100);
        if (runMs > 0) and (Int64(GetTickCount64 - startTick) >= runMs) then
          Break;
      end;
      srv.Stop;
      ConErrLn('[stopped] Z-MediaStudio MCP HTTP server');
      Result := 0;
    finally
      srv.Free;
      core.Free;
    end;
    Exit;
  end;
  if HasArg('--probe') then
  begin
    OpProbe(ArgValue('--probe', ''), res);
    PrintOutcome(res);
    Exit(ord(not res.Ok) * 2);
  end;
  if HasArg('--format-center') then
  begin
    OpFormatCenter(res, ArgValue('--filter', ''));
    PrintOutcome(res);
    Exit(0);
  end;
  if HasArg('--mux') then
  begin
    fpsStr := ArgValue('--fps', '30/1');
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
    OpMuxRaw(ArgValue('--video', ''), ArgValue('--audio', ''), ArgValue('--out', ''),
      ArgValue('--format', 'mp4'), fpsNum, fpsDen, ArgValue('--audio-codec', 'auto'), res);
    PrintOutcome(res);
    Exit(ord(not res.Ok) * 2);
  end;
  if HasArg('--demux') then
  begin
    OpDemux(ArgValue('--in', ''), ArgValue('--out-video', ''), ArgValue('--out-audio', ''), res);
    PrintOutcome(res);
    Exit(ord(not res.Ok) * 2);
  end;
  if HasArg('--transcode') then
  begin
    OpTranscodeAudio(ArgValue('--in', ''), ArgValue('--out', ''), ArgValue('--codec', ''),
      ArgValue('--container', 'auto'), StrToIntDef(ArgValue('--rate', '0'), 0),
      StrToIntDef(ArgValue('--channels', '0'), 0),
      StrToIntDef(ArgValue('--bitrate', '0'), 0), res);
    PrintOutcome(res);
    Exit(ord(not res.Ok) * 2);
  end;
  if HasArg('--gen-demo') then
  begin
    OpGenerateDemo(ArgValue('--out', ''), ArgValue('--format', 'mp4'),
      ArgValue('--vcodec', 'h264'), ArgValue('--acodec', 'aac'),
      StrToIntDef(ArgValue('--width', '160'), 160),
      StrToIntDef(ArgValue('--height', '120'), 120),
      StrToIntDef(ArgValue('--frames', '30'), 30),
      StrToIntDef(ArgValue('--fps', '30'), 30),
      StrToIntDef(ArgValue('--qparam', '28'), 28), res);
    PrintOutcome(res);
    Exit(ord(not res.Ok) * 2);
  end;
end;

end.