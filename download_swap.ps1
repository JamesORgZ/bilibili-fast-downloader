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
function Get-Info {
    # Print first: this step takes 10-30s with no other output, and a
    # blank screen during it looks like a hang (seen 2026-12-03).
    Write-Output '[MirrorSwap] Getting a fresh download link, please wait...'
    $argsList = @('-J', '--no-playlist')
    if ($env:COOKIE_MODE -eq 'file' -and $env:COOKIE_FILE) {
        $argsList += @('--cookies', $env:COOKIE_FILE)
    } elseif ($env:COOKIE_MODE -eq 'firefox') {
        $argsList += @('--cookies-from-browser', 'firefox')
    }
    $argsList += $Url
    $jsonText = & $Ytdlp @argsList 2>$null
    if (-not $jsonText) { return $null }
    try { return (($jsonText -join "`n") | ConvertFrom-Json) } catch { return $null }
}

$info = Get-Info
if (-not $info) { Fail 'Could not get format info.' }
if (-not $info.formats) { Fail 'No formats found.' }

function Select-Video($inf) {
    $inf.formats | Where-Object { [string]$_.format_id -eq $VideoId } | Select-Object -First 1
}
function Select-Audio($inf) {
    $inf.formats | Where-Object { ((-not $_.vcodec) -or $_.vcodec -eq 'none') -and $_.acodec -and $_.acodec -ne 'none' } | Sort-Object { $_.abr } | Select-Object -Last 1
}

$video = Select-Video $info
if (-not $video) { Fail ("Chosen format " + $VideoId + " not found in a fresh check.") }
if (-not $video.url) { Fail 'Chosen format has no download URL.' }

$combined = $video.acodec -and $video.acodec -ne 'none'
if (-not $combined -and -not (Select-Audio $info)) { Fail 'No audio track found.' }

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

function Download-Part($kind, $name) {
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        if ($attempt -gt 1) {
            Write-Output ("[MirrorSwap] " + $kind + " failed on every mirror - retrying with a fresh link, attempt " + $attempt + " of 3...")
            Start-Sleep -Seconds 5
            $fresh = Get-Info
            if ($fresh) { $script:info = $fresh }
        }
        $fmt = $null
        if ($kind -eq 'video') { $fmt = Select-Video $script:info } else { $fmt = Select-Audio $script:info }
        if (-not $fmt -or -not $fmt.url) { continue }
        $dest = Join-Path $tmpDir $name
        Remove-Item $dest -Force
        Remove-Item ($dest + '.aria2') -Force
        $urls = Mirror-Urls $fmt.url
        Write-Output ("[MirrorSwap] Downloading " + $kind + " - trying " + $urls.Count + " mirrors, 16 connections...")
        $a = @('-x16', '-s16', '-k1M', '--file-allocation=none', '--allow-overwrite=true', '--auto-file-renaming=false', '--max-tries=5', '--retry-wait=3', '--summary-interval=10',
               '--header', ('User-Agent: ' + $ua), '--header', 'Referer: https://www.bilibili.com',
               '-d', $tmpDir, '-o', $name) + $urls
        # Run aria2 attached directly to this console (Start-Process
        # -NoNewWindow) so its live progress bar - percent, speed, ETA -
        # shows while downloading. Called with & from a script, the
        # progress display never reaches the screen (seen 2026-12-03).
        $argLine = ($a | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
        $proc = Start-Process -FilePath $Aria2c -ArgumentList $argLine -NoNewWindow -Wait -PassThru
        $proc.WaitForExit()
        # Do not trust the exit code alone: on 2026-12-06 the audio part
        # failed on all mirrors yet the script went on to merge with a
        # missing file. A part only counts when aria2 exited cleanly
        # AND the file is on disk at (nearly) the expected size.
        $ok = ($proc.ExitCode -eq 0)
        if (Test-Path $dest) {
            $len = (Get-Item $dest).Length
            $exp = $fmt.filesize
            if (-not $exp) { $exp = $fmt.filesize_approx }
            if ($exp -and $exp -gt 0) { $ok = $ok -and ($len -ge $exp * 0.99) } else { $ok = $ok -and ($len -gt 0) }
        } else {
            $ok = $false
        }
        if ($ok) { return $true }
    }
    return $false
}

$vext = [string]$video.ext
if (-not $vext) { $vext = 'm4s' }
$vname = 'video.' + $vext
if (-not (Download-Part 'video' $vname)) { Fail 'Video download failed on every mirror.' }
$vpath = Join-Path $tmpDir $vname

$outFile = Join-Path $OutDir ($title + '.mp4')
if ($combined) {
    & $Ffmpeg -y -v error -i $vpath -c copy $outFile
} else {
    $audio0 = Select-Audio $info
    $aext = [string]$audio0.ext
    if (-not $aext) { $aext = 'm4s' }
    $aname = 'audio.' + $aext
    if (-not (Download-Part 'audio' $aname)) { Fail 'Audio download failed on every mirror.' }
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
