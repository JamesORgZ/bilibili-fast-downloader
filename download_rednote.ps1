param(
    [string]$Ytdlp,
    [string]$Aria2c,
    [string]$Ffmpeg,
    [string]$Url,
    [string]$OutDir
)
$ErrorActionPreference = 'SilentlyContinue'
$ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'

function Fail($msg) {
    Write-Output ("[RedNote] " + $msg)
    exit 1
}

# Optional login cookies, exported by James into this file if a post
# ever demands a RedNote login. Not needed for public posts.
$cookieFile = Join-Path $PSScriptRoot 'rednote_cookies.txt'

function Get-Info {
    Write-Output '[RedNote] Getting a fresh download link, please wait...'
    $argsList = @('-J', '--no-playlist')
    if (Test-Path $cookieFile) { $argsList += @('--cookies', $cookieFile) }
    $argsList += $Url
    $jsonText = & $Ytdlp @argsList 2>$null
    if (-not $jsonText) { return $null }
    try { return (($jsonText -join "`n") | ConvertFrom-Json) } catch { return $null }
}

function Select-Format($inf) {
    $fmt = $null
    if ($inf.formats) {
        $fmt = $inf.formats | Where-Object { $_.url } | Sort-Object { $_.filesize } | Select-Object -Last 1
    }
    if (-not $fmt -and $inf.url) { $fmt = $inf }
    return $fmt
}

$info = Get-Info
if (-not $info) { Fail 'Could not get video info.' }
$fmt = Select-Format $info
if (-not $fmt -or -not $fmt.url) { Fail 'No downloadable format found.' }
if ($fmt.ext -eq 'm3u8' -or $fmt.url -match '\.m3u8') { Fail 'Stream format - using the normal downloader.' }

# --- Safe output name from the title ---
$title = [string]$info.title
if (-not $title) { $title = 'rednote-video' }
foreach ($c in [System.IO.Path]::GetInvalidFileNameChars()) { $title = $title.Replace([string]$c, '_') }
$title = $title.Trim().TrimEnd('.')
if ($title.Length -gt 100) { $title = $title.Substring(0, 100).TrimEnd() }
if (-not $title) { $title = 'rednote-video' }
$ext = [string]$fmt.ext
if (-not $ext) { $ext = 'mp4' }

# --- Mirror candidates. The same file path is served by several
# --- Xiaohongshu CDN hosts (qc = Tencent, hw = Huawei, al = Alibaba,
# --- qn = Qiniu, ak = Akamai, bd = Baidu); the sign is path-based, so
# --- swapping only the host works - same trick as the Bilibili mirror
# --- swap. The assigned host can be very slow (bd gave 9-62 KiB/s on
# --- 2026-12-17), so aria2 pulls from all of them at once and the
# --- original host goes last.
function Mirror-Urls($u) {
    $list = @()
    try {
        $uri = [System.Uri]$u
        if ($uri.Host -match '^sns-video-[a-z0-9]+\.xhscdn\.com$') {
            foreach ($h in @('sns-video-qc.xhscdn.com', 'sns-video-hw.xhscdn.com', 'sns-video-al.xhscdn.com', 'sns-video-qn.xhscdn.com', 'sns-video-ak.xhscdn.com')) {
                $cand = $u.Replace('://' + $uri.Host + '/', '://' + $h + '/')
                if ($list -notcontains $cand) { $list += $cand }
            }
        }
    } catch { }
    if ($list -notcontains $u) { $list += $u }
    return $list
}

$tmpDir = Join-Path $env:TEMP ('rednote_dl_' + [System.Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
$tmpFile = Join-Path $tmpDir ($title + '.' + $ext)
$outFile = Join-Path $OutDir ($title + '.' + $ext)

$done = $false
for ($attempt = 1; $attempt -le 3; $attempt++) {
    if ($attempt -gt 1) {
        Write-Output ("[RedNote] Retrying with a fresh link, attempt " + $attempt + " of 3...")
        Start-Sleep -Seconds 5
        $fresh = Get-Info
        if ($fresh) {
            $info = $fresh
            $f2 = Select-Format $info
            if ($f2 -and $f2.url) { $fmt = $f2 }
        }
    }
    $urls = Mirror-Urls $fmt.url
    Write-Output ("[RedNote] Downloading from " + $urls.Count + " servers, 16 connections...")
    Remove-Item $tmpFile -Force
    Remove-Item ($tmpFile + '.aria2') -Force
    $a = @('-x16', '-s16', '-k1M', '--file-allocation=none', '--allow-overwrite=true', '--auto-file-renaming=false', '--max-tries=5', '--retry-wait=3', '--timeout=15', '--connect-timeout=15', '--summary-interval=10',
           '--header', ('User-Agent: ' + $ua), '--header', 'Referer: https://www.xiaohongshu.com',
           '-d', $tmpDir, '-o', ($title + '.' + $ext)) + $urls
    # Run aria2 attached directly to this console so its live progress
    # bar - percent, speed, ETA - shows while downloading.
    $argLine = ($a | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
    $proc = Start-Process -FilePath $Aria2c -ArgumentList $argLine -NoNewWindow -Wait -PassThru
    $proc.WaitForExit()
    # Success means aria2 exited cleanly AND the file is on disk at
    # (nearly) the expected size - never trust the exit code alone.
    $ok = ($proc.ExitCode -eq 0)
    if (Test-Path $tmpFile) {
        $len = (Get-Item $tmpFile).Length
        $exp = $fmt.filesize
        if (-not $exp) { $exp = $fmt.filesize_approx }
        if ($exp -and $exp -gt 0) { $ok = $ok -and ($len -ge $exp * 0.99) } else { $ok = $ok -and ($len -gt 0) }
    } else {
        $ok = $false
    }
    if ($ok) { $done = $true; break }
}
if (-not $done) { Fail 'Download failed on every server.' }

Move-Item $tmpFile $outFile -Force
Remove-Item $tmpDir -Recurse -Force

# --- Thumbnail (best effort only - never fails the download) ---
$targs = @('--skip-download', '--write-thumbnail', '--convert-thumbnails', 'jpg', '--no-playlist', '--ffmpeg-location', $Ffmpeg, '-o', (Join-Path $OutDir $title))
if (Test-Path $cookieFile) { $targs += @('--cookies', $cookieFile) }
$targs += $Url
& $Ytdlp @targs 2>$null | Out-Null

Write-Output ('[RedNote] Saved: ' + $outFile)
exit 0
