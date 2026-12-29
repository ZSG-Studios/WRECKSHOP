#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Edit-File "$copy/tools/windows/packages.psd1" '    zig = @{' '    zigg = @{'
    Edit-File "$copy/tools/windows/rust.psd1" 'rustfmt = ' 'clippy = '
    Assert-Findings (Compare-Inventory $copy $inventory) @(
        'inventory: unexpected pin zigg in tools/windows/packages.psd1'
        'inventory: missing pin zig in tools/windows/packages.psd1'
        'inventory: unexpected pin clippy in tools/windows/rust.psd1'
        'inventory: missing pin rustfmt in tools/windows/rust.psd1')
}
