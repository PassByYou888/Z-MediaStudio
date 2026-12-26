{ Pure Z-MediaKit video transcoder: decode native H.264/H.265 frames,
  optionally decode audio to float PCM, then re-encode with TContainerEncoder.
  No FFmpeg or external process is involved. }

unit MediaKitStudio.Video;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Math, StrUtils,
  MediaKitStudio.Types;

function VideoTranscodeFile(const AInputFile, AOutputFile, AFormatStr,
  AVideoCodecStr, AAudioCodecStr: string; AQuality, ABitrateKbps: Integer;
  AProgress: TStudioProgressProc; ACancel: PBoolean;
  out R: TStudioOutcome): Boolean;

implementation

uses
  Z.Core, Z.MemoryRaster,
  MediaKit.Container.Types, MediaKit.Container.Codec, MediaKit.Container.Base,
  MediaKit.Container.MP4, MediaKit.Container.MKV, MediaKit.Container.FLAC,
  MediaKit.Container.Encode,
  Z.h264.dec.Decoder, Z.h264.Image_LIB, Z.h264.Types,
  Z.h265.Types, Z.h265.Decoder, Z.h265.Image_LIB,
  Z.MiniAudio.Types, MediaKitStudio.Audio;

function FileSizeOfLocal(const AFileName: string): Int64;
var
  sr: TSearchRec;
begin
  if SysUtils.FindFirst(AFileName, faAnyFile, sr) = 0 then
  begin
    Result := sr.Size;
    SysUtils.FindClose(sr);
  end
  else
    Result := 0;
end;

function ParseOutVideoCodec(const S: string; out C: TCodecKind): Boolean;
var
  t: string;
begin
  t := LowerCase(Trim(S));
  Result := True;
  if (t = 'h264') or (t = 'h.264') or (t = 'avc') then
    C := ckH264
  else if (t = 'h265') or (t = 'h.265') or (t = 'hevc') then
    C := ckH265
  else
    Result := False;
end;

function ParseOutAudioCodec(const S: string; out C: TCodecKind): Boolean;
var
  t: string;
begin
  t := LowerCase(Trim(S));
  Result := True;
  if (t = 'aac') then
    C := ckAAC
  else if (t = 'mp3') then
    C := ckMP3
  else if (t = 'flac') then
    C := ckFLAC
  else if (t = 'opus') then
    C := ckOpus
  else if (t = 'none') or (t = '') then
    C := ckUnknown
  else
    Result := False;
end;

function OpenReaderForFile(const AFileName: string; out AReader: TContainerReaderBase;
  out AErr: string): Boolean;
var
  fs: TCore_FileStream;
  inputStream: TCore_Stream;
  header: TBytes;
  n, i: Integer;
begin
  Result := False;
  AReader := nil;
  AErr := '';
  if not FileExists(AFileName) then
  begin
    AErr := '输入文件不存在: ' + AFileName;
    Exit;
  end;
  fs := TCore_FileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    fs.Position := 0;
    n := Integer(Min(Int64(16), fs.Size));
    if n <= 0 then
    begin
      AErr := '输入文件为空';
      Exit;
    end;
    SetLength(header, n);
    fs.ReadBuffer(header[0], n);
    if (Length(header) >= 4) and (header[0] = Ord('f')) and
      (header[1] = Ord('L')) and (header[2] = Ord('a')) and (header[3] = Ord('C')) then
      AReader := TFLACContainerReader.Create
    else if (Length(header) >= 4) and (header[0] = $1A) and (header[1] = $45) and
      (header[2] = $DF) and (header[3] = $A3) then
      AReader := TMKVReader.Create
    else if (Length(header) >= 8) and (header[4] = Ord('f')) and
      (header[5] = Ord('t')) and (header[6] = Ord('y')) and (header[7] = Ord('p')) then
      AReader := TMP4Reader.Create
    else
    begin
      AErr := '无法识别容器格式（支持 MP4 / MKV / FLAC）';
      Exit;
    end;
    fs.Position := 0;
    inputStream := fs;
    fs := nil;
    if not AReader.OpenStream(inputStream, True) then
    begin
      AErr := AReader.LastError;
      AReader.Free;
      AReader := nil;
      Exit;
    end;
    i := 0;
    if AReader.TrackCount <= 0 then
    begin
      AErr := '容器内没有轨道';
      AReader.Free;
      AReader := nil;
      Exit;
    end;
    Result := True;
  finally
    if fs <> nil then
      fs.Free;
  end;
end;

function VideoTranscodeFile(const AInputFile, AOutputFile, AFormatStr,
  AVideoCodecStr, AAudioCodecStr: string; AQuality, ABitrateKbps: Integer;
  AProgress: TStudioProgressProc; ACancel: PBoolean; out R: TStudioOutcome): Boolean;
const
  MAX_AUDIO_SECONDS = 600;
var
  rd: TContainerReaderBase;
  enc: TContainerEncoder;
  fmt: TContainerFormat;
  vCodec, aCodec: TCodecKind;
  vIdx, aIdx, i, sampleCount, nalLen, fpsNum, fpsDen, q, srcRate, srcCh, frames: Integer;
  vInfo: TContainerTrackInfo;
  ti: TContainerTrackInfo;
  data: PByte;
  dataSize, outBytes: Int64;
  sample: TContainerSample;
  au: TByteBuffer;
  pts, fps: Double;
  raster: TMRaster;
  h264Dec: TH264Decoder;
  h265Dec: TH265Decoder;
  img264: Z.h264.Image_LIB.TPlanarImage;
  img265: Z.h265.Types.TPlanarImage;
  vSettings: TContainerVideoEncodeSettings;
  aSettings: TContainerAudioEncodeSettings;
  pcm: TmaSingleArray;
  srcDesc, aErr, f, ext: string;
  fmtStr: string;
  cancelled: Boolean;
  pageTotal: Int64;
  audioLoaded: Boolean;

  procedure Report(APct: Integer; const AStage: string);
  begin
    if Assigned(AProgress) then
      AProgress(APct, AStage);
  end;

  function IsCancelled: Boolean;
  begin
    Result := Assigned(ACancel) and ACancel^;
  end;

begin
  Result := False;
  R.Ok := False;
  R.Summary := '视频转码未完成';
  R.Detail := '';
  R.OutputFile := AOutputFile;
  R.OutputBytes := 0;
  rd := nil;
  enc := nil;
  h264Dec := nil;
  h265Dec := nil;

  if not ParseOutVideoCodec(AVideoCodecStr, vCodec) then
  begin
    R.Summary := '不支持的视频编码: ' + AVideoCodecStr;
    Exit;
  end;
  if not ParseOutAudioCodec(AAudioCodecStr, aCodec) then
  begin
    R.Summary := '不支持的音频编码: ' + AAudioCodecStr;
    Exit;
  end;

  fmtStr := LowerCase(Trim(AFormatStr));
  if fmtStr = '' then
  begin
    ext := LowerCase(ExtractFileExt(AOutputFile));
    if ext = '.mkv' then
      fmtStr := 'mkv'
    else
      fmtStr := 'mp4';
  end;
  if fmtStr = 'mkv' then
    fmt := cfMKV
  else if fmtStr = 'mp4' then
    fmt := cfMP4
  else
  begin
    R.Summary := '视频输出仅支持 MP4 / MKV 容器';
    Exit;
  end;
  if (fmt = cfMP4) and (aCodec in [ckFLAC, ckOpus]) then
  begin
    R.Summary := 'MP4 输出仅支持 AAC / MP3 音频，请改用 MKV';
    Exit;
  end;

  q := AQuality;
  if q < 10 then q := 10;
  if q > 40 then q := 40;
  if ABitrateKbps <= 0 then
    ABitrateKbps := 128;

  Report(2, '读取输入容器…');
  if not OpenReaderForFile(AInputFile, rd, aErr) then
  begin
    R.Summary := '打开输入失败: ' + aErr;
    Exit;
  end;

  try
    vIdx := -1;
    aIdx := -1;
    for i := 0 to rd.TrackCount - 1 do
    begin
      ti := rd.TrackInfo(i);
      if (ti.Kind = tkVideo) and (vIdx < 0) then
        vIdx := i
      else if (ti.Kind = tkAudio) and (aIdx < 0) then
        aIdx := i;
    end;
    if vIdx < 0 then
    begin
      R.Summary := '输入文件没有视频轨道';
      Exit;
    end;
    vInfo := rd.TrackInfo(vIdx);
    if not (vInfo.Codec in [ckH264, ckH265]) then
    begin
      R.Summary := '不支持解码的视频编码: ' + CodecKindName(vInfo.Codec) +
        '（仅支持 H.264 / H.265）';
      Exit;
    end;
    sampleCount := Integer(rd.SampleCount(vIdx));
    if sampleCount <= 0 then
    begin
      R.Summary := '视频轨道没有可解码的样本';
      Exit;
    end;

    fpsNum := 30;
    fpsDen := 1;
    if (vInfo.Timescale > 0) and (sampleCount > 1) then
    begin
      pts := rd.SampleInfo(vIdx, 1).PTS - rd.SampleInfo(vIdx, 0).PTS;
      if pts > 0 then
      begin
        fps := vInfo.Timescale / pts;
        if (fps > 1) and (fps < 121) then
        begin
          fpsNum := Round(fps);
          if fpsNum < 1 then fpsNum := 1;
        end;
      end;
    end;

    { Decode audio first (TContainerEncoder requires LoadAudio before video). }
    audioLoaded := False;
    if (aIdx >= 0) and (aCodec <> ckUnknown) then
    begin
      Report(5, '解码音频轨道…');
      if DecodeAudioFileToPcm(AInputFile, pcm, srcRate, srcCh, srcDesc, aErr) then
      begin
        if (srcCh < 1) or (srcCh > 2) then
        begin
          { Only mono/stereo is supported by the container audio encoders. }
          R.Summary := Format('音频通道数 %d 暂不支持（仅 1-2 声道）', [srcCh]);
          Exit;
        end;
        frames := Length(pcm) div srcCh;
        if (srcRate <= 0) or (frames <= 0) then
        begin
          R.Summary := '音频解码结果为空';
          Exit;
        end;
        if frames / srcRate > MAX_AUDIO_SECONDS then
        begin
          R.Summary := Format('视频内音频超过 %d 秒上限，当前纯 Pascal 编码管道未做流式分块',
            [MAX_AUDIO_SECONDS]);
          Exit;
        end;
        enc := TContainerEncoder.Create(fmt, AOutputFile);
        aSettings := DefaultContainerAudioEncodeSettings(aCodec, srcRate,
          srcCh, ABitrateKbps);
        if not enc.LoadAudio(aSettings, @pcm[0], frames) then
        begin
          R.Summary := '音频编码初始化失败: ' + enc.LastError;
          Exit;
        end;
        audioLoaded := True;
      end
      else
      begin
        { Audio track exists but cannot be decoded: fail instead of a silent
          output that claims audio is included. }
        R.Summary := '音频解码失败: ' + aErr;
        Exit;
      end;
    end;

    if enc = nil then
      enc := TContainerEncoder.Create(fmt, AOutputFile);

    vSettings := DefaultContainerVideoEncodeSettings(vCodec);
    vSettings.Width := vInfo.Width;
    vSettings.Height := vInfo.Height;
    vSettings.FPSNum := fpsNum;
    vSettings.FPSDen := fpsDen;
    vSettings.QParam := q;
    vSettings.Gop := Max(1, fpsNum * 2);
    vSettings.TotalFrames := sampleCount;
    if (vSettings.ThreadCount <= 0) and (not vSettings.AutoThreads) then
      vSettings.AutoThreads := True;
    if not enc.OpenVideo(vSettings) then
    begin
      R.Summary := '视频编码初始化失败: ' + enc.LastError;
      Exit;
    end;

    if vInfo.Codec = ckH264 then
    begin
      h264Dec := TH264Decoder.Create;
      h264Dec.LoopFilterEnable := True;
    end
    else
      h265Dec := TH265Decoder.Create;

    for i := 0 to sampleCount - 1 do
    begin
      if IsCancelled then
      begin
        cancelled := True;
        R.Summary := '视频转码已取消';
        Exit;
      end;

      sample := rd.SampleInfo(vIdx, i);
      if not rd.ReadSample(vIdx, i, data, dataSize) then
      begin
        R.Summary := Format('读取视频样本 %d 失败: %s', [i, rd.LastError]);
        Exit;
      end;
      if dataSize <= 0 then
        Continue;

      au := TByteBuffer.Create;
      try
        if not AppendCodecPrivateAnnexB(au, vInfo.Codec, vInfo.CodecPrivate, nalLen) then
        begin
          R.Summary := '编解码私有数据缺少参数集（SPS/PPS/VPS）';
          Exit;
        end;
        if not AppendSampleAnnexB(au, data, dataSize, nalLen) then
        begin
          R.Summary := Format('视频样本 %d 的 NAL 长度前缀损坏', [i]);
          Exit;
        end;
        if au.Size <= 0 then
          Continue;

        pts := 0;
        if vInfo.Timescale > 0 then
          pts := sample.PTS / vInfo.Timescale;

        raster := TMRaster.Create;
        try
          if h264Dec <> nil then
          begin
            if not h264Dec.DecodeBuffer(uint8_p(au.Data), au.Size) then
            begin
              R.Summary := Format('H.264 解码失败（样本 %d）: %s', [i, h264Dec.Error]);
              Exit;
            end;
            if h264Dec.PictureCount <= 0 then
              Continue;
            img264 := h264Dec.TakePicture(h264Dec.PictureCount - 1);
            h264Dec.ReleasePictures;
            try
              if img264 = nil then
                Continue;
              img264.SaveToRaster(raster);
            finally
              DisposeObject(img264);
            end;
          end
          else
          begin
            img265 := nil;
            try
              img265 := h265Dec.DecodeBuffer(au.Data, au.Size);
            except
              on E: Core_Exception do
              begin
                R.Summary := Format('H.265 解码失败（样本 %d）: %s', [i, E.Message]);
                Exit;
              end;
            end;
            try
              if img265 = nil then
                Continue;
              PlanarToRaster(img265, raster);
            finally
              img265.Free;
            end;
          end;

          if not enc.AddVideoFrame(raster) then
          begin
            R.Summary := Format('视频帧 %d 编码失败: %s', [i, enc.LastError]);
            Exit;
          end;
        finally
          DisposeObject(raster);
        end;
      finally
        au.Free;
      end;

      if (i = 0) or ((i mod 5) = 0) or (i = sampleCount - 1) then
        Report(10 + Round((i + 1) / sampleCount * 82),
          Format('编码视频 %d / %d 帧', [i + 1, sampleCount]));
    end;

    Report(94, '封装输出容器…');
    if not enc.Finish then
    begin
      R.Summary := '封装输出失败: ' + enc.LastError;
      Exit;
    end;

    outBytes := FileSizeOfLocal(AOutputFile);
    if (outBytes <= 0) and not FileExists(AOutputFile) then
    begin
      R.Summary := '编码器未生成输出文件';
      Exit;
    end;

    R.Ok := True;
    R.OutputFile := AOutputFile;
    R.OutputBytes := outBytes;
    R.Summary := Format('视频转换完成：%s %dx%d · %d 帧 · 视频 %s%s',
      [fmtStr, vSettings.Width, vSettings.Height,
       sampleCount, CodecKindName(vCodec),
       IfThen(audioLoaded, ' · 音频 ' + CodecKindName(aCodec), ' · 无音频')]);
    R.Detail := Format('输入=%s → 输出=%s；QParam=%d；FPS≈%d/1。解码/编码均由 Z-MediaKit 原生完成，无 FFmpeg。',
      [AInputFile, AOutputFile, q, fpsNum]);
    Report(100, R.Summary);
    Result := True;
  finally
    if h264Dec <> nil then
      DisposeObject(h264Dec);
    if h265Dec <> nil then
      h265Dec.Free;
    if enc <> nil then
      enc.Free;
    if rd <> nil then
      rd.Free;
  end;
end;

end.