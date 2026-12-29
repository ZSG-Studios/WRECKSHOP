param($copy, $list)
$latin = [Text.Encoding]::Latin1
foreach ($flag in '', '-I', '-L') {
    foreach ($planted in '/q/checkout/src', '/Q/Checkout/src', '/cygdrive/q/checkout/src', '/mnt/q/checkout/src') {
        Assert-Findings (Test-BuildPaths 'bad' $latin.GetBytes("`0$flag$planted`0") @('Q:\checkout')) `
            "consumers: bad holds a build path $planted"
    }
}
foreach ($clean in '/r/checkout', 'faq/checkout', '/cygdrive/q/other', '-X/q/checkout', 'a-I/q/checkout') {
    Assert-Findings (Test-BuildPaths 'ok' $latin.GetBytes("`0$clean`0") @('Q:\checkout')) @()
}
# The real checkout, as a script running in Git Bash writes it.
$root = Split-Path -Parent $toolsDirectory
$msys = "/$($root.Substring(0, 1).ToLowerInvariant())$($root.Substring(2).Replace('\', '/'))"
if (!(Test-BuildPaths 'bad' $latin.GetBytes("`0$msys`0"))) { throw 'the real checkout was not found' }
