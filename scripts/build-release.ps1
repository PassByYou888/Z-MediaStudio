param(
  [string]$Version = '3.1.0',
  [string]$Repo = (Split-Path -Parent $PSScriptRoot),
  [string]$Builder = $env:ZMS_INSTALLER_BUILDER,
  [string]$FfmpegDir = $env:ZMS_FFMPEG_DIR
)

$ErrorActionPreference = 'Stop'
$exe = Join-Path $Repo 'bin\zmediastudio.exe'
if (-not (Test-Path -LiteralPath $exe)) { throw "Missing exe: $exe" }
if (-not $Builder) { throw 'Pass -Builder <zInstaller2LCLBuildTool.exe> or set ZMS_INSTALLER_BUILDER' }
if (-not (Test-Path -LiteralPath $Builder)) { throw "Missing builder: $Builder" }

$stageRoot = Join-Path $Repo 'Temp\stage\Z-MediaStudio'
if (Test-Path -LiteralPath $stageRoot) { Remove-Item -LiteralPath $stageRoot -Recurse -Force }
New-Item -ItemType Directory -Path $stageRoot -Force | Out-Null

Copy-Item -LiteralPath $exe -Destination (Join-Path $stageRoot 'zmediastudio.exe')
# v3 多进程总线必需：ZIPC 原生桥接 DLL（与 exe 同目录）
$zipDll = Join-Path $Repo 'bin\z_ipc_64.dll'
if (-not (Test-Path -LiteralPath $zipDll)) { throw "Missing ZIPC dll: $zipDll" }
Copy-Item -LiteralPath $zipDll -Destination (Join-Path $stageRoot 'z_ipc_64.dll')
# 可选：随包捆绑预编译 FFmpeg（Windows 共享库版：ffmpeg.exe + av*/sw* dll）
if (-not $FfmpegDir) {
  foreach ($cand in @((Join-Path $Repo 'third_party\ffmpeg-win64'), 'G:\Z-Raster\tools\Binary\FFMPEG_x64')) {
    if (Test-Path -LiteralPath (Join-Path $cand 'ffmpeg.exe')) { $FfmpegDir = $cand; break }
  }
}
if ($FfmpegDir -and (Test-Path -LiteralPath (Join-Path $FfmpegDir 'ffmpeg.exe'))) {
  $ffNames = @('ffmpeg.exe','avcodec-57.dll','avdevice-57.dll','avfilter-6.dll','avformat-57.dll','avutil-55.dll','postproc-54.dll','swresample-2.dll','swscale-4.dll')
  foreach ($n in $ffNames) {
    $src = Join-Path $FfmpegDir $n
    if (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination (Join-Path $stageRoot $n) }
  }
  Copy-Item -LiteralPath (Join-Path $Repo 'assets\icon\zmediastudio.ico') -Destination (Join-Path $stageRoot 'zmediastudio.ico')
  "FFMPEG_BUNDLED=$FfmpegDir"
} else {
  'FFMPEG_BUNDLED=none'
}
foreach ($name in @('README.md','README_en.md','LICENSE','THIRD_PARTY_NOTICES.md','PLATFORM_COMPATIBILITY.md','llms.txt')) {
  Copy-Item -LiteralPath (Join-Path $Repo $name) -Destination $stageRoot
}
foreach ($dir in @('docs','integrations','LICENSES','scripts')) {
  Copy-Item -LiteralPath (Join-Path $Repo $dir) -Destination (Join-Path $stageRoot $dir) -Recurse
}
# docs must not ship the builder script or temp files; keep only intended docs.
Get-ChildItem -LiteralPath (Join-Path $stageRoot 'docs') -Filter '*.tmp' -ErrorAction SilentlyContinue | Remove-Item -Force

$setupDir = Join-Path $Repo "dist\Z-MediaStudio-Setup-$Version-win64"
if (Test-Path -LiteralPath $setupDir) { Remove-Item -LiteralPath $setupDir -Recurse -Force }
New-Item -ItemType Directory -Path (Split-Path $setupDir) -Force | Out-Null

$buildLog = Join-Path $Repo 'docs\installer_build_raw.txt'
if (Test-Path -LiteralPath $buildLog) { Remove-Item -LiteralPath $buildLog -Force }
$buildArgs = @(
  '--build',
  '--source', $stageRoot,
  '--output', $setupDir,
  '--software', 'Z-MediaStudio',
  '--folder', (Join-Path $env:ProgramFiles 'Z-MediaStudio'),
  '--copy-installers',
  '--log', $buildLog
)
& $Builder @buildArgs
$deadline = (Get-Date).AddSeconds(180)
do {
  Start-Sleep -Milliseconds 500
  $logText = if (Test-Path -LiteralPath $buildLog) { Get-Content -LiteralPath $buildLog -Raw } else { '' }
  $ready = (Test-Path -LiteralPath (Join-Path $setupDir 'zInstaller2LCL.exe')) -and (Test-Path -LiteralPath (Join-Path $setupDir 'zInstall2.conf')) -and ($logText -match 'RESULT:\s*PASS')
} until ($ready -or (Get-Date) -gt $deadline)
if (-not $ready) { throw "Installer builder did not finish: see $buildLog" }

$zip = Join-Path $Repo "dist\Z-MediaStudio-Setup-$Version-win64.zip"
Add-Type -AssemblyName System.IO.Compression.FileSystem
if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
[System.IO.Compression.ZipFile]::CreateFromDirectory($setupDir, $zip, [System.IO.Compression.CompressionLevel]::Optimal, $true)
Copy-Item -LiteralPath $exe -Destination (Join-Path $Repo 'dist\zmediastudio.exe') -Force
Copy-Item -LiteralPath $zipDll -Destination (Join-Path $Repo 'dist\z_ipc_64.dll') -Force

$sums = @()
foreach ($f in @((Join-Path $Repo 'dist\zmediastudio.exe'), (Join-Path $Repo 'dist\z_ipc_64.dll'), $zip)) {
  $h = (Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash.ToLowerInvariant()
  $sums += "$h  $(Split-Path $f -Leaf)"
}
# keep older version archive lines, replace current lines
$sumFile = Join-Path $Repo 'dist\SHA256SUMS.txt'
$old = if (Test-Path -LiteralPath $sumFile) { Get-Content -LiteralPath $sumFile } else { @() }
$keep = $old | Where-Object { $_ -notmatch 'zmediastudio\.exe$' -and $_ -notmatch 'z_ipc_64\.dll$' -and $_ -notmatch [regex]::Escape("Z-MediaStudio-Setup-$Version-win64.zip") }
Set-Content -LiteralPath $sumFile -Value (@($sums) + $keep) -Encoding UTF8

$files = (Get-ChildItem -LiteralPath $stageRoot -Recurse -File).Count
"STAGE_FILES=$files"
"ZIP=$zip BYTES=$((Get-Item -LiteralPath $zip).Length)"
$sums | ForEach-Object { "SHA256 $_" }
"RESULT: PASS"