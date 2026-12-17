$ErrorActionPreference = 'SilentlyContinue'
$repo = 'JamesORgZ/bilibili-fast-downloader'
$root = $PSScriptRoot

$localVer = 0
$vfile = Join-Path $root 'version.txt'
if (Test-Path $vfile) {
    [int]::TryParse((Get-Content $vfile -Raw).Trim(), [ref]$localVer) | Out-Null
}

$stamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$remoteVer = 0
try {
    $txt = (Invoke-WebRequest -Uri "https://raw.githubusercontent.com/$repo/main/version.txt?t=$stamp" -UseBasicParsing -TimeoutSec 10).Content
    [int]::TryParse($txt.Trim(), [ref]$remoteVer) | Out-Null
} catch { }
if ($remoteVer -le $localVer) { exit 0 }

Write-Output "[Update] New version v$remoteVer found - updating, please wait..."
$tmp = Join-Path $env:TEMP ("bili_update_" + $remoteVer)
if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
New-Item -ItemType Directory -Path $tmp -Force | Out-Null
$zip = Join-Path $tmp 'repo.zip'
try {
    Invoke-WebRequest -Uri "https://codeload.github.com/$repo/zip/refs/heads/main" -OutFile $zip -UseBasicParsing -TimeoutSec 60
    Expand-Archive -Path $zip -DestinationPath $tmp -Force
} catch {
    Write-Output "[Update] Download failed - keeping current version."
    exit 0
}
$inner = Get-ChildItem $tmp -Directory | Where-Object { $_.Name -like 'bilibili-fast-downloader-*' } | Select-Object -First 1
if (-not $inner) {
    Write-Output "[Update] Update package looks wrong - keeping current version."
    exit 0
}
$codeFiles = @('bili_fast_main.bat', 'clean_url.ps1', 'make_cookies.ps1', 'list_formats.ps1', 'download_swap.ps1', 'download_rednote.ps1', 'update.ps1', 'README_MM.md', 'version.txt')
foreach ($f in $codeFiles) {
    $src = Join-Path $inner.FullName $f
    if (Test-Path $src) { Copy-Item $src (Join-Path $root $f) -Force }
}
Write-Output "[Update] Updated to v$remoteVer."
Remove-Item $tmp -Recurse -Force
