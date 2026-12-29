$current = [IO.File]::ReadAllText($noticesPath).Replace("`r`n", "`n")
$text = $current -replace '(?s)<!-- begin:(\w+) -->.*?<!-- end:\1 -->', ''
$catalog = Import-PowerShellDataFile -LiteralPath (Join-Path $toolsDirectory 'windows/packages.psd1')
# How the notices name each catalog entry. Every entry needs a line here.
$labels = @{
    xmake = 'Xmake'; zig = 'Zig'; odin = 'Odin'; wasi = 'WASI SDK'; node = 'Node\.js'; dotnet = '\.NET SDK'
    luauc = '`luau-compile`'
    luau = 'Luau'; asc = 'asc'; binaryen = 'Binaryen'; long = 'long'; c3 = 'c3c'
}
$expected = @{ Rust = $pin.Version }
# The notices have one version for three independently pinned Mono packages.
$components = 'monowasi', 'monosdk', 'monotargets'
$versions = @(foreach ($component in $components) {
    $directory = $catalog[$component].Directory
    if ($directory -isnot [string] -or $directory -cnotmatch '\Amono/([^/]+)/.+\z') {
        throw "Missing or malformed $component directory in windows/packages.psd1."
    }
    $Matches[1]
})
if (@($versions | Sort-Object -Unique -CaseSensitive).Count -ne 1) {
    throw "Mono WASI runtime, SDK and targets disagree in windows/packages.psd1: $($versions -join ', ')."
}
$expected['Mono WASI'] = $versions[0]
foreach ($key in $catalog.Keys) {
    if ($key -cin $components) { continue }
    if (!$labels.ContainsKey($key)) { "packages.psd1 entry '$key' has no name in $PSCommandPath"; continue }
    # binaryen and long sit inside the asc folder, so their versions come from the file name.
    $version = if ($key -in 'binaryen', 'long') {
        [regex]::Match($catalog[$key].Url, '-(\d+(\.\d+)*)[^/]*\.tgz$').Groups[1].Value
    } else { $catalog[$key].Directory.Split('/')[1] }
    # The notices give only Binaryen's major version.
    if ($key -eq 'binaryen') { $version = $version.Split('.')[0] }
    $expected[$labels[$key]] = $version
}
$flat = $text -replace '\s+', ' '
foreach ($label in $expected.Keys) {
    $found = [regex]::Matches($flat, "(?<![\w-])$label (\d[\w.-]*|dev-[\w.-]+)") |
        ForEach-Object { $_.Groups[1].Value.TrimEnd('.') }
    if (!$found) { "$($label -replace '\\'): the notices give no version, the pin is $($expected[$label])" }
    foreach ($version in $found | Where-Object { $_ -cne $expected[$label] } | Select-Object -Unique) {
        "$($label -replace '\\'): notices say $version, the pin is $($expected[$label])"
    }
}
