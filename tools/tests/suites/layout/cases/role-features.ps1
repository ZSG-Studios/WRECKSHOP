#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../common.ps1"

$inventory = Get-Inventory
foreach ($role in $inventory.Roles | Where-Object State -eq 'current') {
    Assert-Content 'game/Cargo.toml' "(?m)^$([regex]::Escape($role.Id))\s*=\s*\["
}
Assert-Content 'game/Cargo.toml' '(?m)^default\s*=\s*\[\s*"client"\s*\]\s*$'
Assert-Content 'game/server/sessions/mod.rs' '(?m)^#\[cfg\(feature = "server"\)\]\r?\n[^\r\n]*\bmod stop;'
Assert-Content 'game/server/mod.rs' '(?m)^#\[cfg\(feature = "server"\)\]\r?\n[^\r\n]*\bmod authority;'
Assert-Content 'game/server/mod.rs' '(?m)^#\[cfg\(feature = "server"\)\]\r?\n[^\r\n]*\bmod simulation;'
