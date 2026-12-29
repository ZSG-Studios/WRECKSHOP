#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../common.ps1"

$inventory = Get-Inventory
$problems = @(Compare-Inventory $root $inventory)
if ($problems) { throw "Checkout differs from tools/tests/expected.psd1:`n$($problems -join "`n")" }
