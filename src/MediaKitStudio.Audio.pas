unit MediaKitStudio.Audio;

{ Audio decode / transcode helpers built on top of Z-MediaKit.
  Sources: WAV (PCM / IEEE float), raw MP3, raw AAC ADTS, native FLAC,
  Opus ZPK, and audio tracks inside MP4 / MKV containers.
  Targets : MP3 / AAC / FLAC / Opus written through TContainerEncoder into
            MP4, MKV or native FLAC. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Math, Z.Core,
  MediaKit.Container.Types, MediaKit.Container, MediaKit.Container.Encode,
  Z.MiniAudio.Types, Z.MiniAudio.Mp3, Z.MiniAudio.AAC, Z.MiniAudio.Flac,
  Z.MiniAudio.Opus;

function DecodeAudioFileToPcm(const AFileName: string; out APcm: TmaSingleArray;
  out ASampleRate, AChannels: Integer; out ASourceDesc: string;
  out AErr: string): Boolean;

function AudioTranscodeFile(const AInFile, AOutFile, ACodecStr, AContainerStr: string;
  ATargetRate, ATargetChannels, ABitrateKbps: Integer;
  out ASummary, ADetail: string): Boolean;

function DescribePcmStats(const APcm: TmaSingleArray; ASampleRate, AChannels: Integer): string;

implementation

{ -------------------------------------------------------------------------- }
{ Small binary helpers                                                       }
{ -------------------------------------------------------------------------- }

function FourCCAt(const AData: TBytes; AOffset: Integer): string;
begin
  Result := '';
  if (AOffset < 0) or (AOffset + 4 > Length(AData)) then
    Exit;
  Result := Chr(AData[AOffset]) + Chr(AData[AOffset + 1]) +
    Chr(AData[AOffset + 2]) + Chr(AData[AOffset + 3]);
end;

function ReadLE16(const AData: TBytes; AOffset: Integer): Integer;
begin
  Result := AData[AOffset] or (AData[AOffset + 1] shl 8);
end;

function ReadLE32(const AData: TBytes; AOffset: Integer): LongWord;
begin
  Result := LongWord(AData[AOffset]) or (LongWord(AData[AOffset + 1]) shl 8) or
    (LongWord(AData[AOffset + 2]) shl 16) or (LongWord(AData[AOffset + 3]) shl 24);
end;

procedure AppendSingles(var ADst: TmaSingleArray; const ASrc: TmaSingleArray;
  ACount: Integer);
var
  old, n: Integer;
begin
  n := ACount;
  if n > Length(ASrc) then
    n := Length(ASrc);
  if n <= 0 then
    Exit;
  old := Length(ADst);
  SetLength(ADst, old + n);
  Move(ASrc[0], ADst[old], n * SizeOf(Single));
end;

function ReadWholeFile(const AFileName: string; out AData: TBytes;
  out AErr: string): Boolean;
var
  fs: TFileStream;
begin
  Result := False;
  AData := nil;
  AErr := '';
  if not FileExists(AFileName) then
  begin
    AErr := '文件不存在: ' + AFileName;
    Exit;
  end;
  try
    fs := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
    try
      SetLength(AData, fs.Size);
      if fs.Size > 0 then
        fs.ReadBuffer(AData[0], fs.Size);
      Result := True;
    finally
      fs.Free;
    end;
  except
    on E: Exception do
      AErr := '读取文件失败: ' + E.Message;
  end;
end;

function ReadFileHead(const AFileName: string; AMaxBytes: Integer;
  out AData: TBytes): Boolean;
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

{ -------------------------------------------------------------------------- }
{ WAV (RIFF/WAVE)                                                            }
{ -------------------------------------------------------------------------- }

function WavParse(const AData: TBytes; out APcm: TmaSingleArray;
  out ASampleRate, AChannels: Integer; out AErr: string): Boolean;
var
  p, sz, dataPos, dataLen, fmtCode, bits, blockAlign: Integer;
  tag: string;
  i, frames: Integer;
  pData: PByte;
  w: Word;
  dw: LongWord;
  v: Double;
  b24: Integer;
  f32: Single;
  f64: Double;
begin
  Result := False;
  APcm := nil;
  ASampleRate := 0;
  AChannels := 0;
  AErr := '';
  if Length(AData) < 12 then
  begin
    AErr := 'WAV 数据过短';
    Exit;
  end;
  if (FourCCAt(AData, 0) <> 'RIFF') or (FourCCAt(AData, 8) <> 'WAVE') then
  begin
    AErr := '不是 RIFF/WAVE 文件';
    Exit;
  end;
  p := 12;
  fmtCode := 0;
  bits := 0;
  blockAlign := 0;
  ASampleRate := 0;
  AChannels := 0;
  dataPos := 0;
  dataLen := 0;
  while p + 8 <= Length(AData) do
  begin
    tag := FourCCAt(AData, p);
    sz := Integer(ReadLE32(AData, p + 4));
    if tag = 'fmt ' then
    begin
      if p + 8 + 16 > Length(AData) then
        Break;
      fmtCode := ReadLE16(AData, p + 8);
      AChannels := ReadLE16(AData, p + 10);
      ASampleRate := Integer(ReadLE32(AData, p + 12));
      blockAlign := ReadLE16(AData, p + 20);
      bits := ReadLE16(AData, p + 22);
      if (fmtCode = $FFFE) and (sz >= 40) and (p + 8 + 26 <= Length(AData)) then
        fmtCode := ReadLE16(AData, p + 8 + 24);
    end
    else if tag = 'data' then
    begin
      dataPos := p + 8;
      dataLen := sz;
      if dataPos + dataLen > Length(AData) then
        dataLen := Length(AData) - dataPos;
    end;
    if sz < 0 then
      Break;
    Inc(p, 8 + sz + (sz and 1));
    if (dataPos > 0) and (fmtCode > 0) then
      Break;
  end;
  if (fmtCode = 0) or (dataPos <= 0) then
  begin
    AErr := 'WAV 缺少 fmt/data 块';
    Exit;
  end;
  if (fmtCode <> 1) and (fmtCode <> 3) then
  begin
    AErr := Format('不支持的 WAV 编码类型 (%d)，仅支持 PCM/IEEE float', [fmtCode]);
    Exit;
  end;
  if (AChannels <= 0) or (AChannels > 8) or (ASampleRate <= 0) then
  begin
    AErr := 'WAV 声道或采样率无效';
    Exit;
  end;
  if (fmtCode = 1) and not ((bits = 8) or (bits = 16) or (bits = 24) or (bits = 32)) then
  begin
    AErr := Format('不支持的 PCM 位深 (%d)', [bits]);
    Exit;
  end;
  if (fmtCode = 3) and not ((bits = 32) or (bits = 64)) then
  begin
    AErr := Format('不支持的浮点位深 (%d)', [bits]);
    Exit;
  end;
  i := bits div 8;
  if i <= 0 then
  begin
    AErr := 'WAV 位深无效';
    Exit;
  end;
  if blockAlign <= 0 then
    blockAlign := i * AChannels;
  frames := dataLen div blockAlign;
  if frames <= 0 then
  begin
    AErr := 'WAV 没有音频帧';
    Exit;
  end;
  SetLength(APcm, frames * AChannels);
  pData := @AData[dataPos];
  for i := 0 to frames * AChannels - 1 do
  begin
    v := 0;
    case fmtCode of
      1:
        case bits of
          8:
            v := (Integer(pData[i]) - 128) / 128.0;
          16:
            begin
              Move(pData[i * 2], w, 2);
              v := SmallInt(w) / 32768.0;
            end;
          24:
            begin
              b24 := Integer(pData[i * 3]) or (Integer(pData[i * 3 + 1]) shl 8) or
                (Integer(ShortInt(pData[i * 3 + 2])) shl 16);
              v := b24 / 8388608.0;
            end;
          32:
            begin
              Move(pData[i * 4], dw, 4);
              v := LongInt(dw) / 2147483648.0;
            end;
        end;
      3:
        begin
          if bits = 32 then
          begin
            Move(pData[i * 4], f32, 4);
            v := f32;
          end
          else if bits = 64 then
          begin
            Move(pData[i * 8], f64, 8);
            v := f64;
          end;
        end;
    end;
    APcm[i] := Single(v);
  end;
  Result := True;
end;

{ -------------------------------------------------------------------------- }
{ Codec decoders                                                             }
{ -------------------------------------------------------------------------- }

function DecodeMp3Bytes(const AData: TBytes; out APcm: TmaSingleArray;
  out ASampleRate, AChannels: Integer; out AErr: string): Boolean;
var
  dec: TmaMp3Decoder;
  res: ma_result;
  total, offset: Int64;
  got: ma_uint64;
  ch: Integer;
begin
  Result := False;
  APcm := nil;
  ASampleRate := 0;
  AChannels := 0;
  AErr := '';
  if Length(AData) = 0 then
  begin
    AErr := 'MP3 数据为空';
    Exit;
  end;
  dec := nil;
  res := TmaMp3Decoder.InitMemory(@AData[0], NativeUInt(Length(AData)), dec);
  if (res <> MA_SUCCESS) or (dec = nil) then
  begin
    AErr := Format('MP3 解码器初始化失败 (%d)', [Integer(res)]);
    Exit;
  end;
  try
    ASampleRate := Integer(dec.SampleRate);
    AChannels := Integer(dec.Channels);
    if (ASampleRate <= 0) or (AChannels <= 0) then
    begin
      AErr := 'MP3 流格式无效';
      Exit;
    end;
    total := dec.LengthInPcmFrames;
    if total <= 0 then
    begin
      AErr := 'MP3 没有 PCM 帧';
      Exit;
    end;
    ch := AChannels;
    SetLength(APcm, total * ch);
    offset := 0;
    while offset < total do
    begin
      res := dec.ReadPcmFrames(@APcm[offset * ch], total - offset, got);
      if got = 0 then
        Break;
      Inc(offset, Int64(got));
      if res = MA_AT_END then
        Break;
      if res <> MA_SUCCESS then
      begin
        AErr := Format('MP3 解码失败 (%d) @frame %d', [Integer(res), offset]);
        Exit;
      end;
    end;
    if offset <= 0 then
    begin
      AErr := 'MP3 解码没有输出 PCM';
      Exit;
    end;
    SetLength(APcm, offset * ch);
    Result := True;
  finally
    dec.Free;
  end;
end;

function DecodeAacBytes(const AData: TBytes; out APcm: TmaSingleArray;
  out ASampleRate, AChannels: Integer; out AErr: string): Boolean;
var
  info: TmaAacStreamInfo;
  pcm: TmaSingleArray;
  err: string;
begin
  Result := False;
  APcm := nil;
  ASampleRate := 0;
  AChannels := 0;
  AErr := '';
  if Length(AData) = 0 then
  begin
    AErr := 'AAC 数据为空';
    Exit;
  end;
  if not ma_aac_decode_stream(@AData[0], Length(AData), info, pcm, err) then
  begin
    AErr := 'AAC 解码失败: ' + err;
    Exit;
  end;
  if (info.SampleRate <= 0) or (info.Channels <= 0) or (Length(pcm) = 0) then
  begin
    AErr := 'AAC 解码器没有输出 PCM';
    Exit;
  end;
  APcm := pcm;
  ASampleRate := info.SampleRate;
  AChannels := info.Channels;
  Result := True;
end;

function DecodeFlacBytes(const AData: TBytes; out APcm: TmaSingleArray;
  out ASampleRate, AChannels: Integer; out AErr: string): Boolean;
var
  ms: TCore_MemoryStream;
  pcm: TmaSingleArray;
  info: TmaFlacStreamInfo;
  err: string;
begin
  Result := False;
  APcm := nil;
  ASampleRate := 0;
  AChannels := 0;
  AErr := '';
  if Length(AData) < 42 then
  begin
    AErr := 'FLAC 数据缺少 STREAMINFO';
    Exit;
  end;
  ms := TCore_MemoryStream.Create;
  try
    ms.WriteBuffer(AData[0], Length(AData));
    ms.Position := 0;
    if not ma_flac_decode_stream_to_pcm_f32(ms, pcm, info, err) then
    begin
      AErr := 'FLAC 解码失败: ' + err;
      Exit;
    end;
  finally
    ms.Free;
  end;
  if (info.SampleRate <= 0) or (info.Channels <= 0) or (Length(pcm) = 0) then
  begin
    AErr := 'FLAC 解码器没有输出 PCM';
    Exit;
  end;
  APcm := pcm;
  ASampleRate := info.SampleRate;
  AChannels := info.Channels;
  Result := True;
end;

function DecodeOpusPackets(const APackets: array of TBytes;
  const AHeadPrivate: TBytes; AHeadChannels: Integer;
  out APcm: TmaSingleArray; out ASampleRate, AChannels: Integer;
  out AErr: string): Boolean;
var
  ch, i, preSkip, inRate, headCh, ret: Integer;
  dec: TmaOpusDecoder;
  buf: TmaSingleArray;
  err: string;
  skip: Int64;
begin
  Result := False;
  APcm := nil;
  ASampleRate := 48000;
  AChannels := 0;
  AErr := '';
  if Length(APackets) = 0 then
  begin
    AErr := 'Opus 流没有数据包';
    Exit;
  end;
  ch := AHeadChannels;
  if Length(AHeadPrivate) > 0 then
    if ma_opus_parse_opus_head(AHeadPrivate, headCh, inRate, preSkip) then
      ch := headCh;
  if (ch <> 1) and (ch <> 2) then
    ch := 2;
  dec := TmaOpusDecoder.Create(ch, 48000);
  try
    for i := 0 to High(APackets) do
    begin
      if Length(APackets[i]) = 0 then
        Continue;
      buf := nil;
      ret := 0;
      if not dec.DecodePacket(@APackets[i][0], Length(APackets[i]), buf, ret, err) then
      begin
        AErr := Format('Opus 解码失败 (packet %d): %s', [i, err]);
        Exit;
      end;
      if ret > 0 then
        AppendSingles(APcm, buf, ret * ch);
    end;
  finally
    dec.Free;
  end;
  if Length(APcm) = 0 then
  begin
    AErr := 'Opus 解码没有输出 PCM';
    Exit;
  end;
  if Length(AHeadPrivate) > 0 then
    if ma_opus_parse_opus_head(AHeadPrivate, headCh, inRate, preSkip) then
      if preSkip > 0 then
      begin
        skip := Int64(preSkip) * ch;
        if skip < Length(APcm) then
        begin
          Move(APcm[skip], APcm[0], (Length(APcm) - skip) * SizeOf(Single));
          SetLength(APcm, Length(APcm) - skip);
        end;
      end;
  AChannels := ch;
  Result := True;
end;

function DecodeOpusZpk(const AData: TBytes; out APcm: TmaSingleArray;
  out ASampleRate, AChannels: Integer; out AErr: string): Boolean;
var
  p, n, i: Integer;
  packets: array of TBytes;
  toc: Byte;
  chGuess: Integer;
begin
  Result := False;
  APcm := nil;
  ASampleRate := 48000;
  AChannels := 0;
  AErr := '';
  p := 0;
  packets := nil;
  while p + 4 <= Length(AData) do
  begin
    n := Integer(ReadLE32(AData, p));
    Inc(p, 4);
    if (n <= 0) or (p + n > Length(AData)) then
      Break;
    i := Length(packets);
    SetLength(packets, i + 1);
    SetLength(packets[i], n);
    Move(AData[p], packets[i][0], n);
    Inc(p, n);
  end;
  if Length(packets) = 0 then
  begin
    AErr := 'Opus ZPK 流为空或格式无效';
    Exit;
  end;
  chGuess := 2;
  toc := packets[0][0];
  if (toc and 4) = 0 then
    chGuess := 1;
  Result := DecodeOpusPackets(packets, nil, chGuess, APcm, ASampleRate, AChannels, AErr);
end;

{ -------------------------------------------------------------------------- }
{ Container audio track decode                                               }
{ -------------------------------------------------------------------------- }

function DecodeContainerAudio(const AFileName: string; out APcm: TmaSingleArray;
  out ASampleRate, AChannels: Integer; out ASourceDesc, AErr: string): Boolean;
var
  rd: TContainerReader;
  i, idx, sampleCount, hdrLen: Integer;
  ti: TContainerTrackInfo;
  data: PByte;
  dataSize: Int64;
  raw: TByteBuffer;
  b: TBytes;
  hdr: array[0..6] of Byte;
  packets: array of TBytes;
  opusErr: string;
  headCh, inRate, preSkip: Integer;
  hh: TBytes;
begin
  Result := False;
  APcm := nil;
  ASampleRate := 0;
  AChannels := 0;
  ASourceDesc := '';
  AErr := '';
  rd := TContainerReader.Create;
  try
    if not rd.OpenFile(AFileName) then
    begin
      AErr := '容器打开失败: ' + rd.LastError;
      Exit;
    end;
    idx := -1;
    for i := 0 to rd.TrackCount - 1 do
    begin
      ti := rd.TrackInfo(i);
      if (ti.Kind = tkAudio) and IsSupportedAudioCodec(ti.Codec) then
      begin
        idx := i;
        Break;
      end;
    end;
    if idx < 0 then
    begin
      AErr := '容器里没有可解码的音频轨（支持 MP3/AAC/FLAC/Opus）';
      Exit;
    end;
    ti := rd.TrackInfo(idx);
    sampleCount := Integer(rd.SampleCount(idx));
    ASourceDesc := Format('容器音轨 %s（%d 样本）', [CodecKindName(ti.Codec), sampleCount]);
    if ti.Codec = ckMP3 then
    begin
      raw := TByteBuffer.Create;
      try
        for i := 0 to sampleCount - 1 do
        begin
          if not rd.ReadSample(idx, i, data, dataSize) then
          begin
            AErr := '读取音频样本失败: ' + rd.LastError;
            Exit;
          end;
          raw.AddMemory(data, dataSize);
        end;
        b := raw.ToBytes;
      finally
        raw.Free;
      end;
      Result := DecodeMp3Bytes(b, APcm, ASampleRate, AChannels, AErr);
    end
    else if ti.Codec = ckAAC then
    begin
      raw := TByteBuffer.Create;
      try
        for i := 0 to sampleCount - 1 do
        begin
          if not rd.ReadSample(idx, i, data, dataSize) then
          begin
            AErr := '读取音频样本失败: ' + rd.LastError;
            Exit;
          end;
          if dataSize <= 0 then
            Continue;
          hdrLen := ma_aac_write_adts_header(ti.SampleRate, ti.Channels,
            Integer(dataSize), @hdr[0]);
          if hdrLen <> 7 then
          begin
            AErr := 'AAC ADTS 头构建失败';
            Exit;
          end;
          raw.AddRaw(hdr[0], 7);
          raw.AddMemory(data, dataSize);
        end;
        b := raw.ToBytes;
      finally
        raw.Free;
      end;
      Result := DecodeAacBytes(b, APcm, ASampleRate, AChannels, AErr);
    end
    else if ti.Codec = ckFLAC then
    begin
      raw := TByteBuffer.Create;
      try
        if Length(ti.CodecPrivate) >= 42 then
          raw.AddBytes(ti.CodecPrivate);
        for i := 0 to sampleCount - 1 do
        begin
          if not rd.ReadSample(idx, i, data, dataSize) then
          begin
            AErr := '读取音频样本失败: ' + rd.LastError;
            Exit;
          end;
          raw.AddMemory(data, dataSize);
        end;
        b := raw.ToBytes;
      finally
        raw.Free;
      end;
      Result := DecodeFlacBytes(b, APcm, ASampleRate, AChannels, AErr);
    end
    else if ti.Codec = ckOpus then
    begin
      packets := nil;
      for i := 0 to sampleCount - 1 do
      begin
        if not rd.ReadSample(idx, i, data, dataSize) then
        begin
          AErr := '读取音频样本失败: ' + rd.LastError;
          Exit;
        end;
        if dataSize <= 0 then
          Continue;
        SetLength(packets, Length(packets) + 1);
        SetLength(packets[High(packets)], Integer(dataSize));
        Move(data^, packets[High(packets)][0], Integer(dataSize));
      end;
      hh := ti.CodecPrivate;
      headCh := ti.Channels;
      opusErr := '';
      inRate := 0;
      preSkip := 0;
      if Length(hh) > 0 then
        ma_opus_parse_opus_head(hh, headCh, inRate, preSkip);
      Result := DecodeOpusPackets(packets, hh, headCh, APcm, ASampleRate,
        AChannels, opusErr);
      if not Result then
        AErr := opusErr;
    end
    else
      AErr := '不支持的音频编码: ' + CodecKindName(ti.Codec);
  finally
    rd.Free;
  end;
end;

{ -------------------------------------------------------------------------- }
{ Public decode entry                                                        }
{ -------------------------------------------------------------------------- }

function DecodeAudioFileToPcm(const AFileName: string; out APcm: TmaSingleArray;
  out ASampleRate, AChannels: Integer; out ASourceDesc: string;
  out AErr: string): Boolean;
var
  head, all: TBytes;
  cf: TContainerFormat;
  codec: TCodecKind;
begin
  Result := False;
  APcm := nil;
  ASampleRate := 0;
  AChannels := 0;
  ASourceDesc := '';
  AErr := '';
  if not FileExists(AFileName) then
  begin
    AErr := '输入文件不存在: ' + AFileName;
    Exit;
  end;
  if not ReadFileHead(AFileName, 64, head) then
  begin
    AErr := '无法读取输入文件头';
    Exit;
  end;
  if (FourCCAt(head, 0) = 'RIFF') and (FourCCAt(head, 8) = 'WAVE') then
  begin
    if not ReadWholeFile(AFileName, all, AErr) then
      Exit;
    ASourceDesc := 'WAV (RIFF/PCM)';
    Result := WavParse(all, APcm, ASampleRate, AChannels, AErr);
    Exit;
  end;
  if ContainerDetectFileFormat(AFileName, cf) then
  begin
    Result := DecodeContainerAudio(AFileName, APcm, ASampleRate, AChannels,
      ASourceDesc, AErr);
    Exit;
  end;
  if ContainerDetectRawAudioFile(AFileName, codec) then
  begin
    if not ReadWholeFile(AFileName, all, AErr) then
      Exit;
    ASourceDesc := '裸流 ' + CodecKindName(codec);
    case codec of
      ckMP3: Result := DecodeMp3Bytes(all, APcm, ASampleRate, AChannels, AErr);
      ckAAC: Result := DecodeAacBytes(all, APcm, ASampleRate, AChannels, AErr);
      ckFLAC: Result := DecodeFlacBytes(all, APcm, ASampleRate, AChannels, AErr);
      ckOpus: Result := DecodeOpusZpk(all, APcm, ASampleRate, AChannels, AErr);
    else
      AErr := '不支持的裸音频编码: ' + CodecKindName(codec);
    end;
    Exit;
  end;
  AErr := '无法识别输入音频格式（支持 WAV / MP3 / AAC ADTS / FLAC / Opus / MP4 / MKV）';
end;

{ -------------------------------------------------------------------------- }
{ PCM channel mapping + linear resample                                      }
{ -------------------------------------------------------------------------- }

function PreparePcm(const APcm: TmaSingleArray; ASrcRate, ASrcCh: Integer;
  ATgtRate, ATgtCh: Integer): TmaSingleArray;
var
  inFrames, outFrames, i, ch, srcCh, j, i0, i1: Integer;
  pos, frac: Double;
  tmp: TmaSingleArray;
  v: Double;
begin
  Result := nil;
  srcCh := ASrcCh;
  if srcCh < 1 then
    srcCh := 1;
  inFrames := Length(APcm) div srcCh;
  if inFrames <= 0 then
    Exit;

  { Step 1: channel mapping }
  SetLength(tmp, inFrames * ATgtCh);
  for i := 0 to inFrames - 1 do
  begin
    if ATgtCh = srcCh then
    begin
      for ch := 0 to ATgtCh - 1 do
        tmp[i * ATgtCh + ch] := APcm[i * srcCh + ch];
    end
    else if (srcCh = 1) and (ATgtCh = 2) then
    begin
      tmp[i * 2] := APcm[i];
      tmp[i * 2 + 1] := APcm[i];
    end
    else if (ATgtCh = 1) then
    begin
      v := 0;
      for ch := 0 to srcCh - 1 do
        v := v + APcm[i * srcCh + ch];
      tmp[i] := Single(v / srcCh);
    end
    else
    begin
      for ch := 0 to ATgtCh - 1 do
        if ch < srcCh then
          tmp[i * ATgtCh + ch] := APcm[i * srcCh + ch]
        else
          tmp[i * ATgtCh + ch] := 0;
    end;
  end;

  { Step 2: linear resample }
  if ATgtRate = ASrcRate then
  begin
    Result := tmp;
    Exit;
  end;
  outFrames := Round(1.0 * inFrames * ATgtRate / ASrcRate);
  if outFrames < 1 then
    outFrames := 1;
  SetLength(Result, outFrames * ATgtCh);
  for j := 0 to outFrames - 1 do
  begin
    pos := 1.0 * j * ASrcRate / ATgtRate;
    i0 := Trunc(pos);
    if i0 >= inFrames then
      i0 := inFrames - 1;
    i1 := i0 + 1;
    if i1 >= inFrames then
      i1 := inFrames - 1;
    frac := pos - i0;
    for ch := 0 to ATgtCh - 1 do
      Result[j * ATgtCh + ch] := Single(tmp[i0 * ATgtCh + ch] * (1 - frac) +
        tmp[i1 * ATgtCh + ch] * frac);
  end;
end;

function DescribePcmStats(const APcm: TmaSingleArray; ASampleRate, AChannels: Integer): string;
var
  frames: Integer;
  secs: Double;
begin
  if AChannels <= 0 then
    AChannels := 1;
  frames := Length(APcm) div AChannels;
  secs := 0;
  if ASampleRate > 0 then
    secs := 1.0 * frames / ASampleRate;
  Result := Format('%d Hz / %d ch / %d 帧 / %.2f 秒', [ASampleRate, AChannels, frames, secs]);
end;

{ -------------------------------------------------------------------------- }
{ Transcode                                                                  }
{ -------------------------------------------------------------------------- }

function ParseAudioCodec(const S: string; out C: TCodecKind): Boolean;
begin
  Result := True;
  if SameText(S, 'mp3') then
    C := ckMP3
  else if SameText(S, 'aac') then
    C := ckAAC
  else if SameText(S, 'flac') then
    C := ckFLAC
  else if SameText(S, 'opus') then
    C := ckOpus
  else
    Result := False;
end;

function ParseAudioContainer(const S: string; ACodec: TCodecKind;
  out F: TContainerFormat): Boolean;
begin
  Result := True;
  if (S = '') or SameText(S, 'auto') then
  begin
    case ACodec of
      ckFLAC: F := cfFLAC;
      ckOpus: F := cfMKV;
    else
      F := cfMP4;
    end;
    Exit;
  end;
  if SameText(S, 'mp4') or SameText(S, 'm4a') then
    F := cfMP4
  else if SameText(S, 'mkv') or SameText(S, 'mka') then
    F := cfMKV
  else if SameText(S, 'flac') then
    F := cfFLAC
  else
    Result := False;
end;

function DefaultBitrate(ACodec: TCodecKind): Integer;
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

function AudioTranscodeFile(const AInFile, AOutFile, ACodecStr, AContainerStr: string;
  ATargetRate, ATargetChannels, ABitrateKbps: Integer;
  out ASummary, ADetail: string): Boolean;
var
  pcm, work: TmaSingleArray;
  srcRate, srcCh, tgtRate, tgtCh, bitrate, frames: Integer;
  codec: TCodecKind;
  fmt: TContainerFormat;
  enc: TContainerEncoder;
  aud: TContainerAudioEncodeSettings;
  srcDesc, err: string;
  sz: Int64;
begin
  Result := False;
  ASummary := '';
  ADetail := '';
  if not ParseAudioCodec(ACodecStr, codec) then
  begin
    ASummary := Format('不支持的音频目标编码: %s（可选 mp3/aac/flac/opus）', [ACodecStr]);
    Exit;
  end;
  if not ParseAudioContainer(AContainerStr, codec, fmt) then
  begin
    ASummary := Format('不支持的输出容器: %s（可选 auto/mp4/mkv/flac）', [AContainerStr]);
    Exit;
  end;
  if (fmt = cfFLAC) and (codec <> ckFLAC) then
  begin
    ASummary := 'FLAC 容器只能承载 FLAC 音频，请把输出容器改为 MP4/MKV 或目标编码改为 FLAC';
    Exit;
  end;
  if AOutFile = '' then
  begin
    ASummary := '输出文件路径为空';
    Exit;
  end;
  if not DecodeAudioFileToPcm(AInFile, pcm, srcRate, srcCh, srcDesc, err) then
  begin
    ASummary := '解码失败: ' + err;
    Exit;
  end;
  tgtRate := ATargetRate;
  if tgtRate <= 0 then
    tgtRate := srcRate;
  if codec = ckOpus then
    tgtRate := 48000;
  if tgtRate < 8000 then
    tgtRate := 8000;
  if tgtRate > 96000 then
    tgtRate := 96000;
  tgtCh := ATargetChannels;
  if tgtCh <= 0 then
    tgtCh := srcCh;
  if tgtCh > 2 then
    tgtCh := 2;
  if tgtCh < 1 then
    tgtCh := 1;
  bitrate := ABitrateKbps;
  if bitrate <= 0 then
    bitrate := DefaultBitrate(codec);
  work := PreparePcm(pcm, srcRate, srcCh, tgtRate, tgtCh);
  frames := Length(work) div tgtCh;
  if frames <= 0 then
  begin
    ASummary := '输入音频没有可用 PCM 帧';
    Exit;
  end;
  if FileExists(AOutFile) then
  begin
    if not DeleteFile(AOutFile) then
    begin
      ASummary := '无法覆盖输出文件（可能被占用）: ' + AOutFile;
      Exit;
    end;
  end;
  try
    enc := TContainerEncoder.Create(fmt, AOutFile);
    try
      aud := DefaultContainerAudioEncodeSettings(codec, tgtRate, tgtCh, bitrate);
      if not enc.LoadAudio(aud, @work[0], frames) then
      begin
        ASummary := '音频编码失败: ' + enc.LastError;
        Exit;
      end;
      if not enc.Finish then
      begin
        ASummary := '封包收尾失败: ' + enc.LastError;
        Exit;
      end;
    finally
      enc.Free;
    end;
  except
    on E: Exception do
    begin
      ASummary := '转码异常: ' + E.ClassName + ': ' + E.Message;
      Exit;
    end;
  end;
  if not FileExists(AOutFile) then
  begin
    ASummary := '输出文件未生成: ' + AOutFile;
    Exit;
  end;
  sz := 0;
  try
    with TFileStream.Create(AOutFile, fmOpenRead or fmShareDenyWrite) do
      try
        sz := Size;
      finally
        Free;
      end;
  except
    sz := 0;
  end;
  if sz <= 0 then
  begin
    ASummary := '输出文件为空: ' + AOutFile;
    Exit;
  end;
  ASummary := Format('转码完成: %s（%s，%s）→ %s/%s，%d Hz，%d 声道，%d kbps，%d 字节',
    [ExtractFileName(AInFile), srcDesc, DescribePcmStats(pcm, srcRate, srcCh),
     CodecKindName(codec), ContainerFormatName(fmt), tgtRate, tgtCh, bitrate, sz]);
  ADetail := '';
  ADetail := ADetail + 'input=' + AInFile + #10;
  ADetail := ADetail + 'decode_source=' + srcDesc + #10;
  ADetail := ADetail + Format('source_pcm=%s', [DescribePcmStats(pcm, srcRate, srcCh)]) + #10;
  ADetail := ADetail + Format('target_codec=%s', [CodecKindName(codec)]) + #10;
  ADetail := ADetail + Format('target_container=%s', [ContainerFormatName(fmt)]) + #10;
  ADetail := ADetail + Format('target_rate=%d', [tgtRate]) + #10;
  ADetail := ADetail + Format('target_channels=%d', [tgtCh]) + #10;
  ADetail := ADetail + Format('target_bitrate_kbps=%d', [bitrate]) + #10;
  ADetail := ADetail + Format('encoded_frames=%d', [frames]) + #10;
  ADetail := ADetail + 'output=' + AOutFile + #10;
  ADetail := ADetail + Format('output_bytes=%d', [sz]);
  Result := sz > 0;
end;

end.