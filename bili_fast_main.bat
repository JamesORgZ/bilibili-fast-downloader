@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion
title Bilibili Fast Downloader - yt-dlp
cd /d "%~dp0"
if not exist "%~dp0clean_url.ps1" (
  echo [ERROR] clean_url.ps1 is missing next to this file.
  echo Put ALL files from the zip in the same folder, then run again.
  pause
  exit /b 1
)
if not exist "%~dp0make_cookies.ps1" (
  echo [ERROR] make_cookies.ps1 is missing next to this file.
  echo Put ALL files from the zip in the same folder, then run again.
  pause
  exit /b 1
)
if not exist "%~dp0list_formats.ps1" (
  echo [ERROR] list_formats.ps1 is missing next to this file.
  echo Put ALL files from the zip in the same folder, then run again.
  pause
  exit /b 1
)
REM download_swap.ps1 arrived in v20, but the v19 updater did not know
REM about it yet, so it was never copied - the swap step then skipped
REM silently. Fetch it directly if it is missing, and say so loudly.
if not exist "%~dp0download_swap.ps1" (
  echo download_swap.ps1 is missing - fetching it now, please wait...
  powershell -NoProfile -Command "Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/JamesORgZ/bilibili-fast-downloader/main/download_swap.ps1' -OutFile '%~dp0download_swap.ps1'"
)
if not exist "%~dp0download_swap.ps1" echo [Note] Mirror-swap file unavailable - downloads will use the classic steps only.
REM download_rednote.ps1 arrived in v30; fetch it directly if the
REM updater has not copied it yet (same bootstrap trap as v20).
if not exist "%~dp0download_rednote.ps1" (
  echo download_rednote.ps1 is missing - fetching it now, please wait...
  powershell -NoProfile -Command "Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/JamesORgZ/bilibili-fast-downloader/main/download_rednote.ps1' -OutFile '%~dp0download_rednote.ps1'"
)
echo ============================================================
echo  Bilibili Fast Downloader (yt-dlp + aria2c)
set "TOOLVER=?"
if exist "%~dp0version.txt" set /p TOOLVER=<"%~dp0version.txt"
echo  Tool version: !TOOLVER!
echo ============================================================
echo.

REM ---------- Find or download yt-dlp ----------
set "YTDLP="
if exist "%~dp0yt-dlp.exe" set "YTDLP=%~dp0yt-dlp.exe"
if not defined YTDLP (
  where yt-dlp >nul 2>nul
  if not errorlevel 1 set "YTDLP=yt-dlp"
)
if not defined YTDLP (
  echo yt-dlp not found. Downloading the official yt-dlp.exe, please wait...
  powershell -NoProfile -Command "Invoke-WebRequest -Uri 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe' -OutFile '%~dp0yt-dlp.exe'"
  if exist "%~dp0yt-dlp.exe" set "YTDLP=%~dp0yt-dlp.exe"
)
if not defined YTDLP (
  echo [ERROR] Could not get yt-dlp. Check your internet and run again,
  echo or download yt-dlp.exe yourself from https://github.com/yt-dlp/yt-dlp/releases
  echo and put it next to this file.
  pause
  exit /b 1
)
echo [OK] yt-dlp ready.

REM ---------- Find ffmpeg (needed to merge video + audio) ----------
set "FFMPEG="
where ffmpeg >nul 2>nul
if not errorlevel 1 (
  for /f "delims=" %%F in ('where ffmpeg') do if not defined FFMPEG set "FFMPEG=%%F"
)
if not defined FFMPEG if exist "%~dp0ffmpeg.exe" set "FFMPEG=%~dp0ffmpeg.exe"
if not defined FFMPEG if exist "%~dp0ffmpeg\bin\ffmpeg.exe" set "FFMPEG=%~dp0ffmpeg\bin\ffmpeg.exe"
if not defined FFMPEG if exist "%~dp0bilibili-downloader\node_modules\ffmpeg-static\ffmpeg.exe" set "FFMPEG=%~dp0bilibili-downloader\node_modules\ffmpeg-static\ffmpeg.exe"
if not defined FFMPEG if exist "%USERPROFILE%\Downloads\bilibili-downloader-setup\bilibili-downloader\node_modules\ffmpeg-static\ffmpeg.exe" set "FFMPEG=%USERPROFILE%\Downloads\bilibili-downloader-setup\bilibili-downloader\node_modules\ffmpeg-static\ffmpeg.exe"
if not defined FFMPEG if exist "%USERPROFILE%\Desktop\bilibili-downloader-setup\bilibili-downloader\node_modules\ffmpeg-static\ffmpeg.exe" set "FFMPEG=%USERPROFILE%\Desktop\bilibili-downloader-setup\bilibili-downloader\node_modules\ffmpeg-static\ffmpeg.exe"
if not defined FFMPEG (
  echo ffmpeg not found. Downloading ffmpeg, please wait - about 80 MB...
  powershell -NoProfile -Command "Invoke-WebRequest -Uri 'https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip' -OutFile '%~dp0ffmpeg.zip'; Expand-Archive -Path '%~dp0ffmpeg.zip' -DestinationPath '%~dp0ffmpeg_extract' -Force; $f = Get-ChildItem -Path '%~dp0ffmpeg_extract' -Filter ffmpeg.exe -Recurse | Select-Object -First 1; if ($f) { Copy-Item $f.FullName '%~dp0ffmpeg.exe' }"
  if exist "%~dp0ffmpeg.exe" set "FFMPEG=%~dp0ffmpeg.exe"
)
if not defined FFMPEG (
  echo [ERROR] Could not get ffmpeg. Video and audio cannot be merged without it.
  echo Send a screenshot of this window.
  pause
  exit /b 1
)
echo [OK] ffmpeg ready.
echo.

REM ---------- Find or download aria2c (splits ONE file into 16 pieces) ----------
REM Bilibili video/audio are single files, so yt-dlp -N alone still uses
REM one connection per file. aria2c is what actually speeds it up.
set "ARIAARG="
set "ARIA2C="
if exist "%~dp0aria2c.exe" set "ARIA2C=%~dp0aria2c.exe"
if not defined ARIA2C (
  where aria2c >nul 2>nul
  if not errorlevel 1 set "ARIA2C=aria2c"
)
if not defined ARIA2C (
  echo aria2c not found. Downloading aria2c for parallel download, please wait...
  powershell -NoProfile -Command "Invoke-WebRequest -Uri 'https://github.com/aria2/aria2/releases/download/release-1.37.0/aria2-1.37.0-win-64bit-build1.zip' -OutFile '%~dp0aria2.zip'; Expand-Archive -Path '%~dp0aria2.zip' -DestinationPath '%~dp0aria2_extract' -Force; $f = Get-ChildItem -Path '%~dp0aria2_extract' -Filter aria2c.exe -Recurse | Select-Object -First 1; if ($f) { Copy-Item $f.FullName '%~dp0aria2c.exe' }"
  if exist "%~dp0aria2c.exe" set "ARIA2C=%~dp0aria2c.exe"
)
if defined ARIA2C (
  set "PATH=%~dp0;%PATH%"
  set "ARIAARG=--external-downloader aria2c --external-downloader-args "aria2c:-x16 -s16 -k1M""
  echo [OK] aria2c ready - each file will be split into 16 parallel pieces.
) else (
  echo [Note] aria2c not available - download will use a single connection and may be slow.
)
REM Save the full aria2 arg OUTSIDE the block above - percent expansion
REM inside a block happens at parse time, so setting it in there left
REM ARIAARG_FULL empty and silently disabled aria2 in v13-v16.
if defined ARIAARG set "ARIAARG_FULL=%ARIAARG%"
echo.

REM ---------- Login cookies: reuse the Mimi Downloader login ----------
REM Chrome direct reading fails on this PC (Administrator account + Chrome
REM App-Bound encryption), so v8 does NOT offer it any more. Instead it
REM converts the login James already did inside Mimi Downloader.
set "COOKIEARG="
set "COOKIE_MODE=none"
set "COOKIE_FILE="
set "COOKIESOUT=%~dp0cookies.txt"
if exist "%~dp0cookies.txt" (
  set "COOKIEARG=--cookies %~dp0cookies.txt"
  set "COOKIE_MODE=file"
  set "COOKIE_FILE=%~dp0cookies.txt"
  echo [OK] Using cookies.txt next to this bat - login will be used for HD.
)
if not defined COOKIEARG (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0make_cookies.ps1" > "%~dp0mimi_login_found.txt"
  if exist "%~dp0cookies.txt" (
    set "COOKIEARG=--cookies %~dp0cookies.txt"
    set "COOKIE_MODE=file"
    set "COOKIE_FILE=%~dp0cookies.txt"
    echo [OK] Found your Mimi Downloader login and made cookies.txt from it.
    echo      HD quality should be available. No Chrome needed.
  )
)
if not defined COOKIEARG (
  echo No Mimi login found and no cookies.txt yet.
  echo Options:
  echo   F = Use Firefox cookies - log in to Bilibili in Firefox first
  echo   Enter = No login - quality may be limited to 480p or 720p
  echo Tip: if you log in inside Mimi Downloader and run this bat again,
  echo      your login will be picked up automatically.
  set /p "COOKIECHOICE=Type F for Firefox, or Enter for no login: "
  if /i "!COOKIECHOICE!"=="F" set "COOKIEARG=--cookies-from-browser firefox"
  if /i "!COOKIECHOICE!"=="F" set "COOKIE_MODE=firefox"
)
if defined COOKIEARG echo [OK] Login cookies ready.
if not defined COOKIEARG echo No login - Bilibili may limit quality.
echo.

set "OUTDIR=%USERPROFILE%\Downloads\Bilibili"
if not exist "%OUTDIR%" mkdir "%OUTDIR%"
echo Downloads will go to: %OUTDIR%
echo.

:LOOP
set "FROMMAP="
set "SWAPOK="
set "URL="
set /p "URL=Paste Bilibili video URL or full share text (empty + Enter to quit): "
if "%URL%"=="" goto END

REM --- Extract and normalize the URL (strips /en/ and share tracking) ---
set "RAWURL=%URL%"
set "CLEANFILE=%~dp0clean_url.txt"
set "CLEANOUT=%CLEANFILE%"
if exist "%CLEANFILE%" del "%CLEANFILE%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0clean_url.ps1"
set "CLEAN="
if exist "%CLEANFILE%" set /p CLEAN=<"%CLEANFILE%"
if "!CLEAN!"=="" (
  echo [ERROR] No URL found in what you pasted. Paste the link again.
  echo.
  goto LOOP
)
set "URL=!CLEAN!"
echo Using URL: !URL!

REM --- RedNote (Xiaohongshu) links take a simple direct path: yt-dlp
REM already knows the site, there is no mirror to swap and usually
REM only one quality. Bilibili links continue to the list below.
set "ISREDNOTE="
if not "!URL:xiaohongshu=!"=="!URL!" set "ISREDNOTE=1"
if not "!URL:xhslink=!"=="!URL!" set "ISREDNOTE=1"
if not "!URL:rednote.com=!"=="!URL!" set "ISREDNOTE=1"
if defined ISREDNOTE goto REDNOTE

REM --- List exact qualities and sizes, let the user pick a number ---
set "MAPFILE=%~dp0formats_map.txt"
if exist "%MAPFILE%" del "%MAPFILE%"
echo Checking available qualities and exact sizes, please wait...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0list_formats.ps1" -Ytdlp "%YTDLP%" -Url "!URL!" -MapFile "%MAPFILE%"
set "FMT="
if exist "%MAPFILE%" (
  set "CHOICE="
  set /p "CHOICE=Choose a number from the list (or t = thumbnail only): "
  if /i "!CHOICE!"=="t" goto THUMBONLY
  for /f "tokens=1,2 delims=|" %%a in (%MAPFILE%) do if "%%a"=="!CHOICE!" set "FMT=%%b"
  if defined FMT set "FROMMAP=1"
)
if not defined FMT (
  echo Could not list formats, or no valid number was chosen.
  echo Falling back to quick quality choice.
  echo Quality: 1 = Best    2 = Max 1080p    3 = Max 720p
  set "Q="
  set /p "Q=Choose 1, 2 or 3: "
  set "FMT=bv*+ba/b"
  if "!Q!"=="2" set "FMT=bv*[height<=1080]+ba/b[height<=1080]/b"
  if "!Q!"=="3" set "FMT=bv*[height<=720]+ba/b[height<=720]/b"
)

REM --- v20: mirror-swap download. Since 2026-12-02 every video on this
REM PC is served by the Akamai mirror, which refuses all downloaders
REM with 403. Bilibili signs the file, not the host, so the same file is
REM served by the Tencent mirrors under the identical path - verified
REM by hand before shipping. download_swap.ps1 tries those first via
REM aria2; if it fails, the classic ladder below still runs.
set "VID="
if defined FMT for /f "tokens=1 delims=+" %%v in ("!FMT!") do set "VID=%%v"
if defined FROMMAP if defined ARIA2C if exist "%~dp0download_swap.ps1" (
  echo.
  echo Downloading via mirror swap - same file, friendlier server...
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0download_swap.ps1" -Ytdlp "%YTDLP%" -Aria2c "%ARIA2C%" -Ffmpeg "%FFMPEG%" -Url "!URL!" -VideoId "!VID!" -OutDir "%OUTDIR%"
  if not errorlevel 1 set "SWAPOK=1"
)
if defined SWAPOK goto DLOK

echo.
set "ARIAARG=%ARIAARG_FULL%"
echo Downloading - aria2c splits each file into 16 parallel pieces...
"%YTDLP%" -N 8 %ARIAARG% --fragment-retries 10 --retries 10 --no-playlist --user-agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36" --referer "https://www.bilibili.com" --write-thumbnail --convert-thumbnails jpg --ffmpeg-location "%FFMPEG%" %COOKIEARG% -f "%FMT%" --merge-output-format mp4 -o "%OUTDIR%\%%(title)s.%%(ext)s" "%URL%"
if not errorlevel 1 goto DLOK
if not defined ARIAARG_FULL goto DLFAIL
echo.
echo The server refused the fast download - some Bilibili mirror
echo servers reject 16 connections. Retrying with 4 connections...
set "ARIAARG=--external-downloader aria2c --external-downloader-args "aria2c:-x4 -s4 -k1M""
"%YTDLP%" -N 8 %ARIAARG% --fragment-retries 10 --retries 10 --no-playlist --user-agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36" --referer "https://www.bilibili.com" --write-thumbnail --convert-thumbnails jpg --ffmpeg-location "%FFMPEG%" %COOKIEARG% -f "%FMT%" --merge-output-format mp4 -o "%OUTDIR%\%%(title)s.%%(ext)s" "%URL%"
if not errorlevel 1 goto DLOK
echo.
echo Retrying with the plain downloader - slower, but some servers prefer it...
"%YTDLP%" -N 8 --fragment-retries 10 --retries 10 --no-playlist --user-agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36" --referer "https://www.bilibili.com" --write-thumbnail --convert-thumbnails jpg --ffmpeg-location "%FFMPEG%" %COOKIEARG% -f "%FMT%" --merge-output-format mp4 -o "%OUTDIR%\%%(title)s.%%(ext)s" "%URL%"
if not errorlevel 1 goto DLOK
echo.
echo Retrying as a real browser - some servers check how the request
echo looks, not just what it says. Slower, but it can get past them.
"%YTDLP%" -N 8 --impersonate chrome --fragment-retries 10 --retries 10 --no-playlist --user-agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36" --referer "https://www.bilibili.com" --write-thumbnail --convert-thumbnails jpg --ffmpeg-location "%FFMPEG%" %COOKIEARG% -f "%FMT%" --merge-output-format mp4 -o "%OUTDIR%\%%(title)s.%%(ext)s" "%URL%"
if not errorlevel 1 goto DLOK
goto DLFAIL

:DLOK
echo.
echo [DONE] Saved in %OUTDIR%
echo.
goto LOOP

:DLFAIL
echo.
echo [FAILED] Something went wrong.
echo If the video needs login and no login was used, log in inside
echo Mimi Downloader once, then run this bat again - it picks the
echo login up automatically and makes a fresh cookies.txt.
echo Note: delete cookies.txt if you ever log out of Mimi.
echo Try the same video again and pick a different quality number -
  echo each quality is a different file on a different server.
  echo Send a screenshot of the error if it keeps failing.
echo.
goto LOOP

:REDNOTE
echo.
echo RedNote link - downloading from all RedNote servers at once...
REM yt-dlp only understands xiaohongshu.com, not the international
REM rednote.com (Unsupported URL) - normalize FIRST so every attempt,
REM aria2 included, gets a URL the extractor accepts. The share
REM token works on both domains (verified 2026-12-17).
set "RNURL=!URL:rednote.com=xiaohongshu.com!"
set "RNCOOKIE="
if exist "%~dp0rednote_cookies.txt" set "RNCOOKIE=--cookies %~dp0rednote_cookies.txt"
REM v30: the assigned RedNote CDN host can be very slow (bd gave
REM 9-62 KiB/s), but the same file is served by several CDN hosts -
REM download_rednote.ps1 pulls from all of them at once, like the
REM Bilibili mirror swap. If it fails, the ladder below still runs.
if defined ARIA2C if exist "%~dp0download_rednote.ps1" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0download_rednote.ps1" -Ytdlp "%YTDLP%" -Aria2c "%ARIA2C%" -Ffmpeg "%FFMPEG%" -Url "!RNURL!" -OutDir "%OUTDIR%"
  if not errorlevel 1 goto DLOK
  echo.
  echo Multi-server download failed - trying the normal way...
)
set "ARIAARG=%ARIAARG_FULL%"
"%YTDLP%" -N 8 %ARIAARG% --fragment-retries 10 --retries 10 --no-playlist --user-agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36" --referer "https://www.xiaohongshu.com" --write-thumbnail --convert-thumbnails jpg --ffmpeg-location "%FFMPEG%" %RNCOOKIE% -o "%OUTDIR%\%%(title)s.%%(ext)s" "!RNURL!"
if not errorlevel 1 goto DLOK
echo.
echo Retrying with aria2c, 4 connections...
set "ARIAARG=--external-downloader aria2c --external-downloader-args "aria2c:-x4 -s4 -k1M""
"%YTDLP%" -N 8 %ARIAARG% --fragment-retries 10 --retries 10 --no-playlist --user-agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36" --referer "https://www.xiaohongshu.com" --write-thumbnail --convert-thumbnails jpg --ffmpeg-location "%FFMPEG%" %RNCOOKIE% -o "%OUTDIR%\%%(title)s.%%(ext)s" "!RNURL!"
if not errorlevel 1 goto DLOK
echo.
echo Retrying with chunked download...
"%YTDLP%" -N 8 --http-chunk-size 10M --fragment-retries 10 --retries 10 --no-playlist --user-agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36" --referer "https://www.xiaohongshu.com" --write-thumbnail --convert-thumbnails jpg --ffmpeg-location "%FFMPEG%" %RNCOOKIE% -o "%OUTDIR%\%%(title)s.%%(ext)s" "!RNURL!"
if not errorlevel 1 goto DLOK
echo.
echo Retrying with the plain downloader...
"%YTDLP%" -N 8 --fragment-retries 10 --retries 10 --no-playlist --user-agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36" --referer "https://www.xiaohongshu.com" --write-thumbnail --convert-thumbnails jpg --ffmpeg-location "%FFMPEG%" %RNCOOKIE% -o "%OUTDIR%\%%(title)s.%%(ext)s" "!RNURL!"
if not errorlevel 1 goto DLOK
echo.
echo [FAILED] Could not download this RedNote post.
echo If the post needs a RedNote login, export xiaohongshu.com
echo cookies from your browser into rednote_cookies.txt next to
echo this bat, then try again. Image-only posts may not download.
echo.
goto LOOP

:THUMBONLY
echo.
echo Downloading thumbnail only...
"%YTDLP%" --skip-download --write-thumbnail --convert-thumbnails jpg --no-playlist --user-agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36" --referer "https://www.bilibili.com" --ffmpeg-location "%FFMPEG%" %COOKIEARG% -o "%OUTDIR%\%%(title)s" "!URL!"
if not errorlevel 1 echo [DONE] Thumbnail saved in %OUTDIR%
if errorlevel 1 echo [FAILED] Could not download the thumbnail.
echo.
goto LOOP

:END
echo Bye.
pause
