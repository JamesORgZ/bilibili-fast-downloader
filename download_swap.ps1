param(
    [string]$Ytdlp,
    [string]$Aria2c,
    [string]$Ffmpeg,
    [string]$Url,
    [string]$VideoId,
    [string]$OutDir
)
$ErrorActionPreference = 'SilentlyContinue'
$ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'

function Fail($msg) {
    Write-Output ("[MirrorSwap] " + $msg)
    exit 1
}

# --- Extract fresh format info (same cookie handling as list_formats) ---
# Print first: this step takes 10-30s with no other output, and a blank
# screen during it looks like a hang (seen 2026-12-03).
Write-Output '[MirrorSwap] Getting a fresh download link, please wait...'
$argsList = @('-J', '--no-playlist')
if ($env:COOKIE_MODE -eq 'file' -and $env:COOKIE_FILE) {
    $argsList += @('--cookies', $env:COOKIE_FILE)
} elseif ($env:COOKIE_MODE -eq 'firefox') {
    $argsList += @('--cookies-from-browser', 'firefox')
}
$argsList += $Url
$jsonText = & $Ytdlp @argsList 2>$null
if (-not $jsonText) { Fail 'Could not get format info.' }
try { $info = ($jsonText -join "`n") | ConvertFrom-Json } catch { Fail 'Could not parse format info.' }
$formats = $info.formats
if (-not $formats) { Fail 'No formats found.' }

$video = $formats | Where-Object { [string]$_.format_id -eq $VideoId } | Select-Object -First 1
if (-not $video) { Fail ("Chosen format " + $VideoId + " not found in a fresh check.") }
if (-not $video.url) { Fail 'Chosen format has no download URL.' }

$combined = $video.acodec -and $video.acodec -ne 'none'
$audio = $null
if (-not $combined) {
    $audio = $formats | Where-Object { ((-not $_.vcodec) -or $_.vcodec -eq 'none') -and $_.acodec -and $_.acodec -ne 'none' } | Sort-Object { $_.abr } | Select-Object -Last 1
    if (-not $audio) { Fail 'No audio track found.' }
}

# --- Safe output name from the title ---
$title = [string]$info.title
if (-not $title) { $title = 'bilibili-video' }
foreach ($c in [System.IO.Path]::GetInvalidFileNameChars()) { $title = $title.Replace([string]$c, '_') }
$title = $title.Trim().TrimEnd('.')
if ($title.Length -gt 100) { $title = $title.Substring(0, 100).TrimEnd() }
if (-not $title) { $title = 'bilibili-video' }

# --- Mirror candidates. Bilibili signs the file path and query, not the
# --- host, so the identical file is served by the Tencent mirrors under
# --- the same path. The Akamai mirror refuses this PC; these do not.
function Mirror-Urls($u) {
    $list = @()
    try {
        $uri = [System.Uri]$u
        $hosts = @('upos-sz-mirrorcosov.bilivideo.com', 'upos-sz-mirrorcos.bilivideo.com', $uri.Host)
        foreach ($h in $hosts) {
            $cand = $u.Replace('://' + $uri.Host + '/', '://' + $h + '/')
            if ($list -notcontains $cand) { $list += $cand }
        }
    } catch {
        $list = @($u)
    }
    return $list
}

$tmpDir = Join-Path $env:TEMP ('bili_swap_' + [System.Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

function Download-Part($fmt, $name) {
    $urls = Mirror-Urls $fmt.url
    Write-Output ("[MirrorSwap] Downloading " + $name + " - trying " + $urls.Count + " mirrors, 16 connections...")
    $a = @('-x16', '-s16', '-k1M', '--file-allocation=none', '--allow-overwrite=true', '--auto-file-renaming=false', '--max-tries=5', '--retry-wait=3', '--summary-interval=10',
           '--header', ('User-Agent: ' + $ua), '--header', 'Referer: https://www.bilibili.com',
           '-d', $tmpDir, '-o', $name) + $urls
    # Run aria2 attached directly to this console (Start-Process
    # -NoNewWindow) so its live progress bar - percent, speed, ETA -
    # shows while downloading. Called with & from a script, the
    # progress display never reaches the screen (seen 2026-12-03).
    $argLine = ($a | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
    $proc = Start-Process -FilePath $Aria2c -ArgumentList $argLine -NoNewWindow -Wait -PassThru
    if ($proc.ExitCode -ne 0) { return $false }
    return (Test-Path (Join-Path $tmpDir $name))
}

$vext = [string]$video.ext
if (-not $vext) { $vext = 'm4s' }
$vname = 'video.' + $vext
if (-not (Download-Part $video $vname)) { Fail 'Video download failed on every mirror.' }
$vpath = Join-Path $tmpDir $vname

$outFile = Join-Path $OutDir ($title + '.mp4')
if ($combined) {
    & $Ffmpeg -y -v error -i $vpath -c copy $outFile
} else {
    $aext = [string]$audio.ext
    if (-not $aext) { $aext = 'm4s' }
    $aname = 'audio.' + $aext
    if (-not (Download-Part $audio $aname)) { Fail 'Audio download failed on every mirror.' }
    $apath = Join-Path $tmpDir $aname
    & $Ffmpeg -y -v error -i $vpath -i $apath -c copy $outFile
}
if (-not (Test-Path $outFile)) { Fail 'Merging video and audio failed.' }

# --- Thumbnail (best effort only - never fails the download) ---
$targs = @('--skip-download', '--write-thumbnail', '--convert-thumbnails', 'jpg', '--no-playlist', '--ffmpeg-location', $Ffmpeg, '-o', (Join-Path $OutDir $title))
if ($env:COOKIE_MODE -eq 'file' -and $env:COOKIE_FILE) {
    $targs += @('--cookies', $env:COOKIE_FILE)
} elseif ($env:COOKIE_MODE -eq 'firefox') {
    $targs += @('--cookies-from-browser', 'firefox')
}
$targs += $Url
& $Ytdlp @targs 2>$null | Out-Null

Remove-Item $tmpDir -Recurse -Force
Write-Output ('[MirrorSwap] Saved: ' + $outFile)
exit 0
