param(
    [string]$Ytdlp,
    [string]$Url,
    [string]$MapFile
)
$ErrorActionPreference = 'SilentlyContinue'

$argsList = @('-J', '--no-playlist')
if ($env:COOKIE_MODE -eq 'file' -and $env:COOKIE_FILE) {
    $argsList += @('--cookies', $env:COOKIE_FILE)
} elseif ($env:COOKIE_MODE -eq 'firefox') {
    $argsList += @('--cookies-from-browser', 'firefox')
}
$argsList += $Url

$jsonText = & $Ytdlp @argsList 2>$null
if (-not $jsonText) { exit 1 }
try { $info = ($jsonText -join "`n") | ConvertFrom-Json } catch { exit 1 }
$formats = $info.formats
if (-not $formats) { exit 1 }
$script:duration = 0
if ($info.duration) { $script:duration = [double]$info.duration }
$script:debugDone = $false
$script:ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'

function Last-ContentLength($text) {
    $ms = [regex]::Matches($text, '(?im)^content-length:\s*(\d+)')
    if ($ms.Count -gt 0) { return [int64]$ms[$ms.Count - 1].Groups[1].Value }
    return 0
}

function Get-ExactSize($f) {
    if ($f.url) {
        # Method 1: ranged GET - Content-Range gives the exact total size.
        # -L follows redirects; early redirect responses carry length 0,
        # so never trust the first Content-Length, only the last one.
        $hdr = & curl.exe -sL -D - -o NUL -m 20 -r 0-0 -A $script:ua -H 'Referer: https://www.bilibili.com' $f.url 2>$null
        $text = $hdr -join "`n"
        if (-not $script:debugDone) {
            $script:debugDone = $true
            [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot 'sizes_debug.txt'), $text)
        }
        $m = [regex]::Match($text, '(?im)^content-range:\s*bytes\s+\d+-\d+/(\d+)')
        if ($m.Success -and [int64]$m.Groups[1].Value -gt 0) { return [int64]$m.Groups[1].Value }
        $cl = Last-ContentLength $text
        if ($cl -gt 0) { return $cl }
        # Method 2: HEAD, again following redirects, last Content-Length wins.
        $hdr2 = & curl.exe -sL -I -m 20 -A $script:ua -H 'Referer: https://www.bilibili.com' $f.url 2>$null
        $cl2 = Last-ContentLength ($hdr2 -join "`n")
        if ($cl2 -gt 0) { return $cl2 }
    }
    if ($f.filesize) { return [int64]$f.filesize }
    if ($f.filesize_approx) { return [int64]$f.filesize_approx }
    # Last resort: estimate from bitrate x duration.
    if ($f.tbr -and $script:duration -gt 0) {
        return [int64]([double]$f.tbr * 1000 / 8 * $script:duration)
    }
    return 0
}

function Codec-Name($vc) {
    if ($vc -like 'avc1*' -or $vc -like 'avc*') { return 'H.264' }
    if ($vc -like 'hvc1*' -or $vc -like 'hev1*' -or $vc -like 'hvc*') { return 'HEVC' }
    if ($vc -like 'av01*') { return 'AV1' }
    return $vc
}

function Fmt-MB($bytes) {
    if ($bytes -le 0) { return '?' }
    return ('{0:F1}' -f ($bytes / 1MB))
}

$videos = @($formats | Where-Object { $_.vcodec -and $_.vcodec -ne 'none' })
$audios = @($formats | Where-Object { (-not $_.vcodec -or $_.vcodec -eq 'none') -and $_.acodec -and $_.acodec -ne 'none' })
if ($videos.Count -eq 0) { exit 1 }

$bestAudio = $audios | Sort-Object { $_.abr } | Select-Object -Last 1
$audioSize = 0
if ($bestAudio) { $audioSize = Get-ExactSize $bestAudio }

$videos = $videos | Sort-Object { $_.height }, { $_.tbr } -Descending

Write-Output ''
Write-Output 'Available qualities - exact sizes:'
Write-Output '-------------------------------------------------------------------'
Write-Output (' No.  Quality   Codec    FPS    Video MB    Total MB with audio')
$map = @()
$i = 0
foreach ($v in $videos) {
    $i++
    $size = Get-ExactSize $v
    $total = 0
    if ($size -gt 0) { $total = $size + $audioSize }
    $q = [string]$v.height + 'p'
    if (-not $v.height -and $v.resolution) { $q = $v.resolution }
    $fps = ''
    if ($v.fps) { $fps = [string][int]$v.fps }
    $line = '{0,4}  {1,-8}  {2,-6}  {3,4}  {4,9}  {5,9}' -f $i, $q, (Codec-Name $v.vcodec), $fps, (Fmt-MB $size), (Fmt-MB $total)
    Write-Output $line
    $combined = $v.acodec -and $v.acodec -ne 'none'
    if ($combined) { $spec = [string]$v.format_id } else { $spec = [string]$v.format_id + '+ba/b' }
    $map += ($i.ToString() + '|' + $spec)
}
Write-Output '-------------------------------------------------------------------'
if ($bestAudio) {
    Write-Output ('Best audio will be added automatically: ' + (Fmt-MB $audioSize) + ' MB')
}
[System.IO.File]::WriteAllText($MapFile, ($map -join "`r`n"))
