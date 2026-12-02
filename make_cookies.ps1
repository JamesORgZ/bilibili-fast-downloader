$out = $env:COOKIESOUT
if (-not $out) { exit 1 }

$candidates = @()
$here = $PSScriptRoot
$candidates += Join-Path $here 'bilibili-downloader\app\common\login\login_info'
$candidates += Join-Path $here 'app\common\login\login_info'
foreach ($base in @($env:USERPROFILE + '\Downloads', $env:USERPROFILE + '\Desktop', $env:USERPROFILE + '\Documents')) {
    $candidates += $base + '\bilibili-downloader-setup\bilibili-downloader\app\common\login\login_info'
    $candidates += $base + '\bilibili-downloader\app\common\login\login_info'
}

$found = $null
foreach ($c in $candidates) {
    if ((Test-Path $c) -and (Select-String -Path $c -Pattern 'SESSDATA' -Quiet)) { $found = $c; break }
}
if (-not $found) {
    $dl = $env:USERPROFILE + '\Downloads'
    if (Test-Path $dl) {
        $hit = Get-ChildItem -Path $dl -Filter 'login_info' -Recurse -Depth 5 -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -like '*bilibili-downloader*' } | Select-Object -First 1
        if ($hit -and (Select-String -Path $hit.FullName -Pattern 'SESSDATA' -Quiet)) { $found = $hit.FullName }
    }
}
if (-not $found) { exit 1 }

try {
    $json = Get-Content -Path $found -Raw | ConvertFrom-Json
    $cookies = $json.cookies
    if (-not $cookies) { exit 1 }
    $lines = @('# Netscape HTTP Cookie File', '# Made from Mimi Downloader login')
    $count = 0
    foreach ($c in $cookies) {
        if (-not $c.key -or $null -eq $c.value) { continue }
        $domain = [string]$c.domain
        if (-not $domain) { $domain = 'bilibili.com' }
        if (-not $domain.StartsWith('.')) { $domain = '.' + $domain }
        $cpath = [string]$c.path
        if (-not $cpath) { $cpath = '/' }
        $expiry = 1893456000
        if ($c.expires) {
            try { $expiry = ([DateTimeOffset]([DateTime]::Parse([string]$c.expires))).ToUnixTimeSeconds() } catch {}
        }
        $lines += ($domain + "`tTRUE`t" + $cpath + "`tFALSE`t" + $expiry + "`t" + $c.key + "`t" + $c.value)
        $count++
    }
    if ($count -eq 0) { exit 1 }
    [System.IO.File]::WriteAllText($out, ($lines -join "`r`n") + "`r`n", [System.Text.Encoding]::ASCII)
    Write-Output $found
} catch { exit 1 }
