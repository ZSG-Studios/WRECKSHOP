# The license texts for the built website must follow the website lockfile.
$lock = Get-Content -LiteralPath (Join-Path $root 'website/package-lock.json') -Raw | ConvertFrom-Json -AsHashtable
$bundle = Get-Content -LiteralPath (Join-Path $root 'LICENSES/third-party/website-bundle.txt') -Raw
$heads = [regex]::Matches($bundle, '(?m)^npm (\S+) (\S+) \(.*\), locked in website/package-lock\.json\r?$')
if (!$heads.Count) { 'website-bundle.txt names no locked package' }
foreach ($head in $heads) {
    $name, $version = $head.Groups[1].Value, $head.Groups[2].Value
    $locked = $lock.packages["node_modules/$name"].version
    if ($locked -cne $version) { "website-bundle.txt: $name is $version, the lockfile has $locked" }
}
