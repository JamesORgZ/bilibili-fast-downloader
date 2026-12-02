$text = $env:RAWURL
$out = $env:CLEANOUT
if (-not $text -or -not $out) { exit 1 }
$m = [regex]::Match($text, 'https?://[^\s]+')
if (-not $m.Success) { exit 1 }
$url = $m.Value.TrimEnd([char[]]'.,;)')

# Normalize Bilibili video URLs to the canonical form yt-dlp understands:
# strip language prefixes like /en/ and drop share-tracking parameters,
# but keep ?p= (multi-part videos need it).
$vm = [regex]::Match($url, 'bilibili\.com/(?:[a-z]{2}/)?video/(BV[0-9A-Za-z]+|av[0-9]+)')
if ($vm.Success) {
    $clean = 'https://www.bilibili.com/video/' + $vm.Groups[1].Value
    $pm = [regex]::Match($url, '[?&]p=([0-9]+)')
    if ($pm.Success) { $clean = $clean + '?p=' + $pm.Groups[1].Value }
    $url = $clean
} else {
    $bm = [regex]::Match($url, 'bilibili\.com/bangumi/play/(ss[0-9]+|ep[0-9]+)')
    if ($bm.Success) {
        $url = 'https://www.bilibili.com/bangumi/play/' + $bm.Groups[1].Value
    }
}

[System.IO.File]::WriteAllText($out, $url)
