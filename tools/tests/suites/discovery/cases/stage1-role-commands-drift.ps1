#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Edit-File "$copy/xmake.lua" 'role-graph, live-session,' 'role-graph,'
    Edit-File "$copy/tools/wreckshop.ps1" "'play-server','role-graph'," "'play-server',"
    Assert-Findings (Compare-Inventory $copy $inventory) @(
        'inventory: mismatch xmake.lua: commands'
        'inventory: mismatch tools/wreckshop.ps1: commands')
}
