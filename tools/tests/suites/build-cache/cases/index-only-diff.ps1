#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-CacheFixture $CaseRoot 'index' {
    param($copy)
    Invoke-Git $copy add -A
    Invoke-Git $copy commit -q -m control
    $clean = Get-DiffIdentity $copy
    $file = "$copy/README.md"
    $original = [IO.File]::ReadAllBytes($file)
    try {
        Set-Content -LiteralPath $file -Value 'index-only change'
        Invoke-Git $copy add -- README.md
    } finally { [IO.File]::WriteAllBytes($file, $original) }
    if ((Get-DiffIdentity $copy) -ceq $clean) { throw 'An index-only edit disappeared from the source identity.' }
    Invoke-Git $copy add -- README.md
    if ((Get-DiffIdentity $copy) -cne $clean) { throw 'Restoring the index did not recover the original source identity.' }
}
