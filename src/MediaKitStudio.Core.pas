{ Z-MediaStudio core operations shared by the LCL UI and the MCP server.

  Everything here is a thin, honest wrapper around Z-MediaKit:
    * OpProbe               - format + container track probing
    * OpFormatCenter        - format profile/capability matrix
    * OpMuxRaw              - raw H.264/H.265 + raw audio -> MP4/MKV/FLAC
    * OpDemux               - MP4/MKV/FLAC -> raw Annex-B + raw audio
    * OpTranscodeAudio      - WAV/MP3/AAC/FLAC/Opus/MP4/MKV -> MP3/AAC/FLAC/Opus
    * OpGenerateDemo        - synthetic sample clip encoded in-process }

unit MediaKitStudio.Core;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Math,
  MediaKit.Container.Types, MediaKit.Container, MediaKit.Container.Encode,
  MediaKit.FormatCenter, Z.Core, Z.MemoryRaster, Z.MiniAudio.Types,
  MediaKitStudio.Types, MediaKitStudio.Audio;

const
  C_STUDIO_NAME = 'Z-MediaStudio';
  C_STUDIO_VERSION = '2.0.0';
  C_STUDIO_ENGINE = 'Z-MediaKit';

type
  TStudioOutcome = MediaKitStudio.Types.TStudioOutcome;
  TStudioProgressProc = MediaKitStudio.Types.TStudioProgressProc;
  TStudioLogProc = MediaKitStudio.Types.TStudioLogProc;

function InitOutcome(const ASummary: string = ''): TStudioOutcome;
function StudioBuildInfo: string;
function StudioPingSummary: string;

function ParseContainerFormatName(const S: string; out F: TContainerFormat): Boolean;
function ContainerFormatToStr(F: TContainerFormat): string;
function ParseCodecName(const S: string; AllowAuto: Boolean; out C: TCodecKind): Boolean;
function CodecToStr(C: TCodecKind): string;

function FileSizeOf(const AFileName: string): Int64;
function ReadFileHead(const AFileName: string; AMaxBytes: Integer; out AData: TBytes): Boolean;

procedure CollectTracks(const AFileName: string; ARows: TStrings);
procedure CollectFormatCenterRows(ARows: TStrings);

procedure OpProbe(const AFileName: string; out R: TStudioOutcome);
procedure OpFormatCenter(out R: TStudioOutcome; const AFilter: string = '');
procedure OpMuxRaw(const AVideoFile, AAudioFile, AOutputFile, AFormatStr: string;
  AFPSNum, AFPSDen: Integer; const AAudioCodecStr: string; out R: TStudioOutcome);
procedure OpDemux(const AInputFile, AOutputVideoFile, AOutputAudioFile: string;
  out R: TStudioOutcome);
procedure OpTranscodeAudio(const AInputFile, AOutputFile, ACodecStr, AContainerStr: string;
  ASampleRate, AChannels, ABitrateKbps: Integer; out R: TStudioOutcome);
procedure OpTranscodeVideo(const AInputFile, AOutputFile, AFormatStr, AVideoCodecStr,
  AAudioCodecStr: string; AQuality, ABitrateKbps: Integer;
  AProgress: TStudioProgressProc; ACancel: PBoolean; out R: TStudioOutcome);
procedure OpGenerateDemo(const AOutputFile, AFormatStr, ACodecStr, AAudioCodecStr: string;
  AWidth, AHeight, AFrames, AFPS, AQParam: Integer; out R: TStudioOutcome);
procedure OpStreamPush(const AProtocol, AUrl, AInputFile: string;
  ARealtime: Boolean; ATimeoutMs: Integer; AProgress: TStudioProgressProc;
  ALog: TStudioLogProc; ACancel: PBoolean; out R: TStudioOutcome);
procedure OpStreamPull(const AProtocol, AUrl, AOutputFile: string;
  ADurationSeconds, ATimeoutMs: Integer; AProgress: TStudioProgressProc;
  ALog: TStudioLogProc; ACancel: PBoolean; out R: TStudioOutcome);

implementation

uses
  MediaKitStudio.Video, MediaKitStudio.Stream;

function InitOutcome(const ASummary: string): TStudioOutcome;
begin
  Result.Ok := False;
  Result.Summary := ASummary;
  Result.Detail := '';
  Result.OutputFile := '';
  Result.OutputBytes := 0;
end;

function StudioBuildInfo: string;
begin
  Result := Format('%s %s（引擎 %s）', [C_STUDIO_NAME, C_STUDIO_VERSION, C_STUDIO_ENGINE]);
end;

function StudioPingSummary: string;
begin
  Result := Format('%s service ok, engine=%s, version=%s', [C_STUDIO_NAME, C_STUDIO_ENGINE, C_STUDIO_VERSION]);
end;

function ParseContainerFormatName(const S: string; out F: TContainerFormat): Boolean;
var
  t: string;
begin
  Result := True;
  t := LowerCase(Trim(S));
  if (t = '.mp4') or (t = 'm4a') or (t = '.m4a') then
    t := 'mp4';
  if (t = '.mkv') or (t = 'mka') or (t = '.mka') then
    t := 'mkv';
  if (t = '.flac') then
    t := 'flac';
  if t = 'mp4' then
    F := cfMP4
  else if t = 'mkv' then
    F := cfMKV
  else if t = 'flac' then
    F := cfFLAC
  else
    Result := False;
end;

function ContainerFormatToStr(F: TContainerFormat): string;
begin
  case F of
    cfMP4: Result := 'mp4';
    cfMKV: Result := 'mkv';
    cfFLAC: Result := 'flac';
  else
    Result := 'unknown';
  end;
end;

function ParseCodecName(const S: string; AllowAuto: Boolean; out C: TCodecKind): Boolean;
var
  t: string;
begin
  Result := True;
  t := LowerCase(Trim(S));
  if t = '' then
    t := 'auto';
  if (t = 'auto') then
  begin
    C := ckUnknown;
    if not AllowAuto then
      Result := False;
    Exit;
  end;
  if (t = 'h264') or (t = 'h.264') or (t = 'avc') or (t = 'avc1') then
    C := ckH264
  else if (t = 'h265') or (t = 'h.265') or (t = 'hevc') or (t = 'hvc1') then
    C := ckH265
  else if t = 'mp3' then
    C := ckMP3
  else if t = 'aac' then
    C := ckAAC
  else if t = 'flac' then
    C := ckFLAC
  else if t = 'opus' then
    C := ckOpus
  else if t = 'none' then
    C := ckUnknown
  else
    Result := False;
end;

function CodecToStr(C: TCodecKind): string;
begin
  Result := LowerCase(CodecKindName(C));
end;

function FileSizeOf(const AFileName: string): Int64;
var
  fs: TFileStream;
begin
  Result := 0;
  if not FileExists(AFileName) then
    Exit;
  try
    fs := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
    try
      Result := fs.Size;
    finally
      fs.Free;
    end;
  except
    Result := 0;
  end;
end;

function ReadFileHead(const AFileName: string; AMaxBytes: Integer; out AData: TBytes): Boolean;
var
  fs: TFileStream;
  n: Int64;
begin
  Result := False;
  AData := nil;
  if not FileExists(AFileName) then
    Exit;
  try
    fs := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
    try
      n := fs.Size;
      if n > AMaxBytes then
        n := AMaxBytes;
      SetLength(AData, n);
      if n > 0 then
        fs.ReadBuffer(AData[0], n);
      Result := True;
    finally
      fs.Free;
    end;
  except
    Result := False;
  end;
end;

function FrameRateToStr(ATimescale: Int64; ASamples: Int64; ASecs: Double): string; forward;

procedure CollectTracks(const AFileName: string; ARows: TStrings);
var
  rd: TContainerReader;
  i: Integer;
  ti: TContainerTrackInfo;
  secs: Double;
  durStr, privStr: string;
begin
  ARows.Clear;
  rd := TContainerReader.Create;
  try
    if not rd.OpenFile(AFileName) then
      Exit;
    for i := 0 to rd.TrackCount - 1 do
    begin
      ti := rd.TrackInfo(i);
      if ti.Timescale > 0 then
        secs := 1.0 * ti.Duration / ti.Timescale
      else
        secs := 0;
      durStr := Format('%.2f s', [secs]);
      privStr := Format('%d B', [Length(ti.CodecPrivate)]);
      if ti.Kind = tkVideo then
        ARows.Add(Format('video #%d|%s|%dx%d @ %s|%d|%s|%s|%d',
          [ti.Index, CodecKindName(ti.Codec), ti.Width, ti.Height,
           FrameRateToStr(ti.Timescale, ti.SampleCount, secs), ti.SampleCount,
           durStr, privStr, ti.KeyFrameCount]))
      else
        ARows.Add(Format('audio #%d|%s|%d Hz · %d ch · %d kbps|%d|%s|%s|-',
          [ti.Index, CodecKindName(ti.Codec), ti.SampleRate, ti.Channels,
           ti.Bitrate, ti.SampleCount, durStr, privStr]));
    end;
  finally
    rd.Free;
  end;
end;

function FrameRateToStr(ATimescale: Int64; ASamples: Int64; ASecs: Double): string;
var
  fps: Double;
begin
  fps := 0;
  if ASecs > 0 then
    fps := ASamples / ASecs;
  if fps <= 0 then
    Result := '? fps'
  else if Abs(fps - Round(fps)) < 0.05 then
    Result := Format('%.0f fps', [fps])
  else
    Result := Format('%.2f fps', [fps]);
end;

procedure CollectFormatCenterRows(ARows: TStrings);
var
  i: Integer;
  info: TMediaFileFormatInfo;
begin
  ARows.Clear;
  for i := 0 to FormatCenterCount - 1 do
  begin
    info := FormatCenterInfoByIndex(i);
    ARows.Add(Format('%s|%s|%s|%s|%s|%s',
      [info.Name, info.CanonicalExtension, info.MimeType, info.ContainerName,
       CodecKindName(info.Codec), info.Capabilities]));
  end;
end;

procedure OpProbe(const AFileName: string; out R: TStudioOutcome);
var
  L: TStringList;
  mf: TMediaFileFormat;
  info: TMediaFileFormatInfo;
  head, all: TBytes;
  cf: TContainerFormat;
  rawc: TCodecKind;
  desc: string;
  rows: TStringList;
  i: Integer;
  p: string;
begin
  R := InitOutcome;
  if not FileExists(AFileName) then
  begin
    R.Summary := '文件不存在: ' + AFileName;
    Exit;
  end;
  p := ExpandFileName(AFileName);
  R.OutputFile := p;
  L := TStringList.Create;
  rows := TStringList.Create;
  try
    L.Add('file=' + p);
    L.Add(Format('size_bytes=%d', [FileSizeOf(AFileName)]));
    mf := FormatCenterFindByExtension(AFileName);
    if mf <> mffUnknown then
    begin
      info := FormatCenterInfo(mf);
      L.Add('by_extension=' + info.Name + ' (' + info.Extensions + ')');
      L.Add('mime=' + info.MimeType);
      L.Add('container_description=' + info.ContainerName);
      L.Add('primary_codec=' + CodecKindName(info.Codec));
      L.Add('capabilities=' + info.Capabilities);
      L.Add('container_io=' + BoolToStr(info.HasContainerFormat, True));
    end
    else
      L.Add('by_extension=unknown');
    if ReadFileHead(AFileName, 64, head) then
    begin
      mf := FormatCenterDetect(head);
      L.Add('by_magic=' + FormatCenterName(mf));
    end;
    if ContainerDetectFileFormat(AFileName, cf) then
    begin
      L.Add('container=' + ContainerFormatName(cf));
      CollectTracks(AFileName, rows);
      L.Add(Format('tracks=%d', [rows.Count]));
      for i := 0 to rows.Count - 1 do
        L.Add('  ' + StringReplace(rows[i], '|', '  ', [rfReplaceAll]));
    end
    else
      L.Add('container=none');
    if ContainerDetectRawAudioFile(AFileName, rawc) then
      L.Add('raw_audio_codec=' + CodecKindName(rawc));
    desc := ContainerDescribeFile(AFileName);
    if desc <> '' then
    begin
      L.Add('');
      L.Add('--- container describe ---');
      L.Add(desc);
    end;
    R.Ok := True;
    R.Summary := Format('探测完成: %s，%s', [ExtractFileName(AFileName), FormatCenterName(FormatCenterFindByExtension(AFileName))]);
    R.Detail := L.Text;
  finally
    L.Free;
    rows.Free;
  end;
end;

procedure OpFormatCenter(out R: TStudioOutcome; const AFilter: string);
var
  L, rows: TStringList;
  i: Integer;
  f: string;
  line: string;
  info: TMediaFileFormatInfo;
  matched: Integer;
begin
  R := InitOutcome;
  f := LowerCase(Trim(AFilter));
  L := TStringList.Create;
  rows := TStringList.Create;
  try
    CollectFormatCenterRows(rows);
    L.Add('=== Z-MediaKit FormatCenter（格式与能力矩阵）===');
    matched := 0;
    for i := 0 to rows.Count - 1 do
    begin
      info := FormatCenterInfoByIndex(i);
      line := Format('%s | 扩展名 %s | MIME %s | %s | %s', [info.Name, info.Extensions,
        info.MimeType, info.ContainerName, CodecKindName(info.Codec)]);
      if (f = '') or (Pos(f, LowerCase(line)) > 0) then
      begin
        Inc(matched);
        L.Add(Format('[%d] %s', [i + 1, line]));
        L.Add('    能力: ' + info.Capabilities);
        L.Add('    容器读写支持: ' + BoolToStr(info.HasContainerFormat, True));
      end;
    end;
    L.Add('');
    L.Add(Format('共 %d 个格式档案，匹配 %d 个', [rows.Count, matched]));
    R.Ok := True;
    R.Summary := Format('FormatCenter: 共 %d 个格式档案', [rows.Count]);
    R.Detail := L.Text;
  finally
    L.Free;
    rows.Free;
  end;
end;

procedure OpMuxRaw(const AVideoFile, AAudioFile, AOutputFile, AFormatStr: string;
  AFPSNum, AFPSDen: Integer; const AAudioCodecStr: string; out R: TStudioOutcome);
var
  fmt: TContainerFormat;
  acodec: TCodecKind;
  err: string;
  ok: Boolean;
  detail: string;
begin
  R := InitOutcome;
  if not ParseContainerFormatName(AFormatStr, fmt) then
  begin
    R.Summary := '不支持的输出容器: ' + AFormatStr + '（可选 mp4/mkv/flac）';
    Exit;
  end;
  if not ParseCodecName(AAudioCodecStr, True, acodec) then
  begin
    R.Summary := '不支持的音频编码参数: ' + AAudioCodecStr;
    Exit;
  end;
  if (AVideoFile = '') and (AAudioFile = '') then
  begin
    R.Summary := '至少需要视频裸流或音频裸流其中一项';
    Exit;
  end;
  if AOutputFile = '' then
  begin
    R.Summary := '输出文件路径为空';
    Exit;
  end;
  if (AVideoFile <> '') and not FileExists(AVideoFile) then
  begin
    R.Summary := '视频裸流文件不存在: ' + AVideoFile;
    Exit;
  end;
  if (AAudioFile <> '') and not FileExists(AAudioFile) then
  begin
    R.Summary := '音频裸流文件不存在: ' + AAudioFile;
    Exit;
  end;
  if AFPSNum <= 0 then
    AFPSNum := 30;
  if AFPSDen <= 0 then
    AFPSDen := 1;
  if (AVideoFile <> '') and ((AFPSNum <= 0) or (AFPSDen <= 0)) then
  begin
    R.Summary := '视频帧率无效';
    Exit;
  end;
  if FileExists(AOutputFile) then
    if not DeleteFile(AOutputFile) then
    begin
      R.Summary := '无法覆盖输出文件（可能被占用）: ' + AOutputFile;
      Exit;
    end;
  ok := ContainerMuxRawFilesEx(fmt, AVideoFile, AAudioFile, AOutputFile,
    AFPSNum, AFPSDen, acodec, err);
  if not ok then
  begin
    R.Summary := '封装失败: ' + err;
    Exit;
  end;
  if (not FileExists(AOutputFile)) or (FileSizeOf(AOutputFile) <= 0) then
  begin
    R.Summary := '封装后输出文件缺失或为空';
    Exit;
  end;
  R.Ok := True;
  R.OutputFile := AOutputFile;
  R.OutputBytes := FileSizeOf(AOutputFile);
  R.Summary := Format('封装完成: %s → %s，%d 字节', [ContainerFormatName(fmt),
    ExtractFileName(AOutputFile), R.OutputBytes]);
  detail := '';
  detail := detail + 'container=' + ContainerFormatName(fmt) + #10;
  detail := detail + 'video_input=' + AVideoFile + #10;
  detail := detail + 'audio_input=' + AAudioFile + #10;
  detail := detail + Format('fps=%d/%d', [AFPSNum, AFPSDen]) + #10;
  detail := detail + 'audio_codec_request=' + AAudioCodecStr + #10;
  detail := detail + 'output=' + AOutputFile + #10;
  detail := detail + Format('output_bytes=%d', [R.OutputBytes]);
  R.Detail := detail;
end;

procedure OpDemux(const AInputFile, AOutputVideoFile, AOutputAudioFile: string;
  out R: TStudioOutcome);
var
  err: string;
  ok: Boolean;
  szV, szA: Int64;
begin
  R := InitOutcome;
  if not FileExists(AInputFile) then
  begin
    R.Summary := '输入容器文件不存在: ' + AInputFile;
    Exit;
  end;
  if (AOutputVideoFile = '') and (AOutputAudioFile = '') then
  begin
    R.Summary := '至少需要指定一个输出路径（视频裸流或音频裸流）';
    Exit;
  end;
  if (AOutputVideoFile <> '') and FileExists(AOutputVideoFile) then
    if not DeleteFile(AOutputVideoFile) then
    begin
      R.Summary := '无法覆盖输出文件（可能被占用）: ' + AOutputVideoFile;
      Exit;
    end;
  if (AOutputAudioFile <> '') and FileExists(AOutputAudioFile) then
    if not DeleteFile(AOutputAudioFile) then
    begin
      R.Summary := '无法覆盖输出文件（可能被占用）: ' + AOutputAudioFile;
      Exit;
    end;
  ok := ContainerDemuxFile(AInputFile, AOutputVideoFile, AOutputAudioFile, err);
  if not ok then
  begin
    R.Summary := '解封装失败: ' + err;
    Exit;
  end;
  szV := 0;
  szA := 0;
  if AOutputVideoFile <> '' then
    szV := FileSizeOf(AOutputVideoFile);
  if AOutputAudioFile <> '' then
    szA := FileSizeOf(AOutputAudioFile);
  R.Ok := True;
  R.OutputBytes := szV + szA;
  if AOutputVideoFile <> '' then
    R.OutputFile := AOutputVideoFile
  else
    R.OutputFile := AOutputAudioFile;
  R.Summary := Format('解封装完成: %s，视频裸流 %d 字节，音频裸流 %d 字节',
    [ExtractFileName(AInputFile), szV, szA]);
  R.Detail := 'input=' + AInputFile + #10 +
    'output_video=' + AOutputVideoFile + #10 +
    Format('video_bytes=%d', [szV]) + #10 +
    'output_audio=' + AOutputAudioFile + #10 +
    Format('audio_bytes=%d', [szA]);
end;

procedure OpTranscodeAudio(const AInputFile, AOutputFile, ACodecStr, AContainerStr: string;
  ASampleRate, AChannels, ABitrateKbps: Integer; out R: TStudioOutcome);
var
  summary, detail: string;
  ok: Boolean;
begin
  R := InitOutcome;
  if not FileExists(AInputFile) then
  begin
    R.Summary := '输入音频文件不存在: ' + AInputFile;
    Exit;
  end;
  ok := AudioTranscodeFile(AInputFile, AOutputFile, ACodecStr, AContainerStr,
    ASampleRate, AChannels, ABitrateKbps, summary, detail);
  R.Summary := summary;
  R.Detail := detail;
  if not ok then
    Exit;
  R.Ok := True;
  R.OutputFile := AOutputFile;
  R.OutputBytes := FileSizeOf(AOutputFile);
end;

procedure OpTranscodeVideo(const AInputFile, AOutputFile, AFormatStr, AVideoCodecStr,
  AAudioCodecStr: string; AQuality, ABitrateKbps: Integer;
  AProgress: TStudioProgressProc; ACancel: PBoolean; out R: TStudioOutcome);
var
  outR: TStudioOutcome;
begin
  R := InitOutcome;
  if not FileExists(AInputFile) then
  begin
    R.Summary := '输入视频文件不存在: ' + AInputFile;
    Exit;
  end;
  if not VideoTranscodeFile(AInputFile, AOutputFile, AFormatStr, AVideoCodecStr,
    AAudioCodecStr, AQuality, ABitrateKbps, AProgress, ACancel, outR) then
  begin
    R.Summary := outR.Summary;
    R.Detail := outR.Detail;
    R.OutputFile := AOutputFile;
    Exit;
  end;
  R.Ok := True;
  R.Summary := outR.Summary;
  R.Detail := outR.Detail;
  R.OutputFile := AOutputFile;
  R.OutputBytes := FileSizeOf(AOutputFile);
end;

{ ---- synthetic sample generator (same recipe as Z-MediaKit demo media) ---- }

procedure FillFramePattern(Raster: TMRaster; AWidth, AHeight, AIndex: Integer);
var
  x, y, v: Integer;
  r, g, b: Byte;
begin
  Raster.SetSize(AWidth, AHeight, RColor(14, 22, 38));
  for y := 0 to AHeight - 1 do
    for x := 0 to AWidth - 1 do
    begin
      v := (x * 2 + y + AIndex * 9) mod 256;
      r := Byte(32 + ((v + AIndex * 11) mod 180));
      g := Byte(48 + ((x * 3 + AIndex * 15) mod 170));
      b := Byte(80 + ((y * 4 + AIndex * 7) mod 160));
      Raster.DirectPixel[x, y] := RColor(r, g, b);
    end;
end;

function MakeTonePcm(ASampleRate, AChannels, AFrames: Integer): TmaSingleArray;
var
  i, ch: Integer;
  t, base: Double;
begin
  SetLength(Result, AFrames * AChannels);
  for i := 0 to AFrames - 1 do
  begin
    t := 1.0 * i / ASampleRate;
    base := 0.22 * Sin(2 * Pi * 440 * t) * (0.72 + 0.28 * Sin(2 * Pi * 3 * t));
    for ch := 0 to AChannels - 1 do
      if ch = 0 then
        Result[i * AChannels + ch] := Single(base)
      else
        Result[i * AChannels + ch] := Single(base * 0.8);
  end;
end;

function AudioBitrateFor(ACodec: TCodecKind): Integer;
begin
  case ACodec of
    ckMP3: Result := 192;
    ckAAC: Result := 128;
    ckFLAC: Result := 512;
    ckOpus: Result := 96;
  else
    Result := 128;
  end;
end;

procedure OpGenerateDemo(const AOutputFile, AFormatStr, ACodecStr, AAudioCodecStr: string;
  AWidth, AHeight, AFrames, AFPS, AQParam: Integer; out R: TStudioOutcome);
var
  fmt: TContainerFormat;
  vcodec, acodec: TCodecKind;
  enc: TContainerEncoder;
  vs: TContainerVideoEncodeSettings;
  aud: TContainerAudioEncodeSettings;
  raster: TMRaster;
  pcm: TmaSingleArray;
  sampleRate, channels, pcmFrames, i: Integer;
  haveVideo, haveAudio: Boolean;
  err: string;
begin
  R := InitOutcome;
  err := '';
  if not ParseContainerFormatName(AFormatStr, fmt) then
  begin
    R.Summary := '不支持的输出容器: ' + AFormatStr + '（可选 mp4/mkv/flac）';
    Exit;
  end;
  if not ParseCodecName(ACodecStr, True, vcodec) then
  begin
    R.Summary := '不支持的视频编码: ' + ACodecStr + '（可选 h264/h265/auto）';
    Exit;
  end;
  if not ParseCodecName(AAudioCodecStr, True, acodec) then
  begin
    R.Summary := '不支持的音频编码: ' + AAudioCodecStr + '（可选 mp3/aac/flac/opus/none）';
    Exit;
  end;
  if AOutputFile = '' then
  begin
    R.Summary := '输出文件路径为空';
    Exit;
  end;
  if AWidth <= 0 then
    AWidth := 160;
  if AHeight <= 0 then
    AHeight := 120;
  if AFrames <= 0 then
    AFrames := 30;
  if AFPS <= 0 then
    AFPS := 30;
  if AQParam <= 0 then
    AQParam := 28;
  haveVideo := (vcodec = ckH264) or (vcodec = ckH265);
  haveAudio := acodec <> ckUnknown;
  if (not haveVideo) and (not haveAudio) then
  begin
    R.Summary := '视频编码和音频编码不能同时为 none';
    Exit;
  end;
  if (fmt = cfFLAC) and (haveVideo or (acodec <> ckFLAC)) then
  begin
    R.Summary := 'FLAC 容器仅支持 FLAC 音频、不能带视频';
    Exit;
  end;
  if FileExists(AOutputFile) then
    if not DeleteFile(AOutputFile) then
    begin
      R.Summary := '无法覆盖输出文件（可能被占用）: ' + AOutputFile;
      Exit;
    end;
  enc := nil;
  raster := nil;
  try
    enc := TContainerEncoder.Create(fmt, AOutputFile);
    if haveAudio then
    begin
      sampleRate := 44100;
      if acodec = ckOpus then
        sampleRate := 48000;
      channels := 2;
      pcmFrames := Round(1.0 * sampleRate * AFrames / AFPS);
      pcm := MakeTonePcm(sampleRate, channels, pcmFrames);
      aud := DefaultContainerAudioEncodeSettings(acodec, sampleRate, channels,
        AudioBitrateFor(acodec));
      if not enc.LoadAudio(aud, @pcm[0], pcmFrames) then
      begin
        err := 'LoadAudio 失败: ' + enc.LastError;
        R.Summary := '生成演示素材失败: ' + err;
        Exit;
      end;
    end;
    if haveVideo then
    begin
      vs := DefaultContainerVideoEncodeSettings(vcodec);
      vs.Width := AWidth;
      vs.Height := AHeight;
      vs.FPSNum := AFPS;
      vs.FPSDen := 1;
      vs.QParam := AQParam;
      vs.TotalFrames := AFrames;
      if not enc.OpenVideo(vs) then
      begin
        R.Summary := 'OpenVideo 失败: ' + enc.LastError;
        Exit;
      end;
      raster := TMRaster.Create;
      for i := 0 to AFrames - 1 do
      begin
        FillFramePattern(raster, AWidth, AHeight, i);
        if not enc.AddVideoFrame(raster) then
        begin
          R.Summary := Format('AddVideoFrame(%d) 失败: %s', [i, enc.LastError]);
          Exit;
        end;
      end;
    end;
    if not enc.Finish then
    begin
      R.Summary := 'Finish 失败: ' + enc.LastError;
      Exit;
    end;
  except
    on E: Exception do
      err := E.ClassName + ': ' + E.Message;
  end;
  if raster <> nil then
    raster.Free;
  if enc <> nil then
    enc.Free;
  if err <> '' then
  begin
    R.Summary := '生成演示素材异常: ' + err;
    Exit;
  end;
  if (not FileExists(AOutputFile)) or (FileSizeOf(AOutputFile) <= 0) then
  begin
    R.Summary := '输出文件缺失或为空: ' + AOutputFile;
    Exit;
  end;
  R.Ok := True;
  R.OutputFile := AOutputFile;
  R.OutputBytes := FileSizeOf(AOutputFile);
  R.Summary := Format('演示素材已生成: %s → %s（%s）%d 字节', [ContainerFormatName(fmt),
    ExtractFileName(AOutputFile),
    Trim(CodecKindName(vcodec) + '/' + CodecKindName(acodec)), R.OutputBytes]);
  R.Detail := 'container=' + ContainerFormatName(fmt) + #10 +
    'video_codec=' + CodecKindName(vcodec) + #10 +
    'audio_codec=' + CodecKindName(acodec) + #10 +
    Format('size=%dx%d frames=%d fps=%d qparam=%d', [AWidth, AHeight, AFrames, AFPS, AQParam]) + #10 +
    'output=' + AOutputFile + #10 +
    Format('output_bytes=%d', [R.OutputBytes]);
end;

procedure OpStreamPush(const AProtocol, AUrl, AInputFile: string;
  ARealtime: Boolean; ATimeoutMs: Integer; AProgress: TStudioProgressProc;
  ALog: TStudioLogProc; ACancel: PBoolean; out R: TStudioOutcome);
var
  proto: TStudioStreamProtocol;
  outR: TStudioOutcome;
begin
  R := InitOutcome;
  if not ParseStreamProtocol(AProtocol, proto) then
  begin
    R.Summary := '不支持的流协议: ' + AProtocol + '（支持 rtmp / rtsp）';
    Exit;
  end;
  if not FileExists(AInputFile) then
  begin
    R.Summary := '推流输入文件不存在: ' + AInputFile;
    Exit;
  end;
  if StreamPushFile(proto, AUrl, AInputFile, ARealtime, ATimeoutMs,
    AProgress, ALog, ACancel, outR) then
    R := outR
  else
    R := outR;
end;

procedure OpStreamPull(const AProtocol, AUrl, AOutputFile: string;
  ADurationSeconds, ATimeoutMs: Integer; AProgress: TStudioProgressProc;
  ALog: TStudioLogProc; ACancel: PBoolean; out R: TStudioOutcome);
var
  proto: TStudioStreamProtocol;
  outR: TStudioOutcome;
begin
  R := InitOutcome;
  if not ParseStreamProtocol(AProtocol, proto) then
  begin
    R.Summary := '不支持的流协议: ' + AProtocol + '（支持 rtmp / rtsp）';
    Exit;
  end;
  StreamPullToFile(proto, AUrl, AOutputFile, ADurationSeconds, ATimeoutMs,
    AProgress, ALog, ACancel, outR);
  R := outR;
end;

end.