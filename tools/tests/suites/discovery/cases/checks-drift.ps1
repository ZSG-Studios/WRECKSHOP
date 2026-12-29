#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    ($inventory.Checks | Where-Object Id -ceq 'N0').Lead = 'Nobody'
    $found = @(Compare-Inventory $copy $inventory)
    if (!($found -clike 'inventory: unexpected check N0|Nobody|*') -or !($found -clike 'inventory: missing check N0|*')) {
        throw "found:`n$($found -join "`n")"
    }
}
