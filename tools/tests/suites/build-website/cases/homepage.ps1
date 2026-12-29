if ($Pages -cnotcontains 'index.html' -or !(Get-Item -LiteralPath (Join-Path $Dist 'index.html')).Length) {
    throw 'Missing or empty website home page.'
}
if ($caseRoot) {
    $literal = Join-Path $caseRoot 'site [ab]'
    $decoy = Join-Path $caseRoot 'site a'
    foreach ($folder in $literal, $decoy) { [void][IO.Directory]::CreateDirectory($folder) }
    Set-Content -LiteralPath (Join-Path $literal 'index.html') -Value 'fixture'
    $found = @(Get-WebsitePages $literal)
    if ($found.Count -ne 1 -or $found[0] -cne 'index.html') {
        throw 'Website page enumeration did not preserve a literal output path.'
    }
}
