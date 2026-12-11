@echo off
setlocal DisableDelayedExpansion
set "XIANXIA_GALLERY_ROOT=%~dp0"

if not "%~2"=="" goto usage
if not "%~1"=="" if /i not "%~1"=="--no-open" goto usage

"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -Command "$galleryLog = Join-Path ([IO.Path]::GetTempPath()) ('xianxia-gallery-' + [guid]::NewGuid() + '.log'); & (Join-Path $env:XIANXIA_GALLERY_ROOT 'launch.ps1') -GodotArguments @('--audio-driver','Dummy','--log-file',$galleryLog,'--script','res://tools/generate_animation_preview.gd'); if ($LASTEXITCODE -ne 0) { exit 1 }"
if errorlevel 1 exit /b %errorlevel%
if not exist "%XIANXIA_GALLERY_ROOT%animation-previews.html" exit /b 1

exit /b 0

:usage
echo Usage: generate-animation-previews.cmd [--no-open] >&2
exit /b 2
