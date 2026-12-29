#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    . "$toolsDirectory/runs.ps1"
    Invoke-Git $copy init -q
    Invoke-Git $copy add -A
    Invoke-Git $copy commit -q -m control
    $clean = Get-DiffIdentity $copy
    $name = "caf$([char]0xE9).txt"
    Set-Content -LiteralPath "$copy/$name" -Value 'one'
    $one = Get-DiffIdentity $copy
    Set-Content -LiteralPath "$copy/$name" -Value 'two'
    $two = Get-DiffIdentity $copy
    if ($one -ceq $clean -or $two -ceq $one) { throw 'An untracked file did not change the identity.' }
}
