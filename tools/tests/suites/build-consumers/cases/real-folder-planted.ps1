param($copy, $list)
$latin = [Text.Encoding]::Latin1
# One folder under a drive matches no path shape, so only the folder search finds it.
foreach ($planted in 'Q:\checkout', 'q:/CHECKOUT', 'Q:\\checkout') {
    Assert-Findings (Test-BuildPaths 'bad' $latin.GetBytes("`0$planted`0") @('Q:\checkout')) `
        "consumers: bad holds a build path $planted"
}
Assert-Findings (Test-BuildPaths 'ok' $latin.GetBytes("`0Q:\other`0") @('Q:\checkout')) @()
# By default the real checkout and profile folders are the ones searched.
foreach ($folder in (Split-Path -Parent $toolsDirectory), $env:USERPROFILE) {
    if (!(Test-BuildPaths 'bad' $latin.GetBytes("`0$($folder.Replace('\', '/'))`0"))) {
        throw 'a real folder was not found'
    }
}
