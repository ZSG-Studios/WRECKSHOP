#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    # The QuickJS pin as it was before its removal.
    Edit-File "$copy/tools/windows/packages.psd1" '    xmake = @{' "    quickjs = @{ Directory = 'quickjs/old' }`n    xmake = @{"
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: unexpected pin quickjs in tools/windows/packages.psd1'
}
