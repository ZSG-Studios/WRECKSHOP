#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    . "$toolsDirectory/runs.ps1"
    Set-Content -LiteralPath "$copy/.git" -Value 'gitdir: nowhere'
    try { $null = Get-DiffIdentity $copy } catch { return }
    throw 'A failing Git looked like a clean tree.'
}
