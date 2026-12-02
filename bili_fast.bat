@echo off
REM ============================================================
REM  Bilibili Fast Downloader - launcher
REM  This file never changes. It checks for updates first, then
REM  runs bili_fast_main.bat. Updates replace only code files;
REM  cookies.txt, yt-dlp.exe and aria2c.exe are never touched.
REM ============================================================
cd /d "%~dp0"
if exist "%~dp0update.ps1" powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0update.ps1"
if not exist "%~dp0bili_fast_main.bat" (
  echo [ERROR] bili_fast_main.bat is missing.
  echo Extract the full zip into this folder once, then run again.
  pause
  exit /b 1
)
call "%~dp0bili_fast_main.bat"
