#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../common.ps1"

$inventory = Get-Inventory
foreach ($path in $inventory.Files) { Assert-SourceFile $path }
