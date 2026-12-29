#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Edit-File "$copy/Cargo.toml" '"game/runtime/addon-worker",' "'game/extra', `"game/runtime/addon-worker`","
    [void][IO.Directory]::CreateDirectory("$copy/game/extra/src")
    Set-Content -LiteralPath "$copy/game/extra/Cargo.toml" -Value "[package]`nname = `"extra`"`nversion = `"0.0.0`""
    Set-Content -LiteralPath "$copy/game/extra/src/lib.rs" -Value ''
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: unexpected member game/extra'
}
