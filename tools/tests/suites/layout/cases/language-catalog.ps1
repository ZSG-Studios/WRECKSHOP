#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../common.ps1"

$inventory = Get-Inventory
# The compiler catalog and the launcher must offer exactly the expected languages.
$ids = @((Import-PowerShellDataFile "$toolsDirectory/addons/catalog.psd1").Targets | ForEach-Object Id)
$launcher = "$toolsDirectory/wreckshop.ps1"
$listedIds = @(& $launcher list | ForEach-Object Id)
$expectedIds = ($inventory.Languages | Sort-Object) -join ','
foreach ($actualIds in @($ids, $listedIds)) {
    if ((($actualIds | Sort-Object) -join ',') -cne $expectedIds) {
        throw "Unexpected addon catalog: $($actualIds -join ', ')"
    }
}
foreach ($id in $inventory.Languages) {
    $selected = @(& $launcher list -Language $id | ForEach-Object Id)
    if ($selected.Count -ne 1 -or $selected[0] -cne $id) { throw "CLI cannot select $id" }
}
