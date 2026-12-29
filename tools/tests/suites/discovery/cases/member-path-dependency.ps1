#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    [void][IO.Directory]::CreateDirectory("$copy/game/shared/extra/src")
    Set-Content -LiteralPath "$copy/game/shared/extra/Cargo.toml" -Value "[package]`nname = `"wreckshop-extra`"`nversion = `"0.0.0`""
    Set-Content -LiteralPath "$copy/game/shared/extra/src/lib.rs" -Value ''
    Add-Content -LiteralPath "$copy/game/Cargo.toml" -Value "`n[dependencies.wreckshop-extra]`npath = `"shared/extra`""
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: unexpected member game/shared/extra'
}
