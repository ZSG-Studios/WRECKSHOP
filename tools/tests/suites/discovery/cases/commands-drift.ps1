#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Edit-File "$copy/xmake.lua" 'run-history, upstream' 'upstream'
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: mismatch xmake.lua: commands'
}
