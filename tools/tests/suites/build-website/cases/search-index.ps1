$scriptPath = Join-Path $Dist 'pagefind/pagefind.js'
if (!(Test-Path -LiteralPath $scriptPath -PathType Leaf) -or !(Get-Item -LiteralPath $scriptPath).Length) {
    throw 'Missing or empty website search index.'
}
