#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../common.ps1"
. "$PSScriptRoot/../../../suite-registry.ps1"

$suitesRoot = Join-Path $toolsDirectory 'tests/suites'
$registered = @(Get-RegisteredSuites -Root $suitesRoot)
foreach ($directory in Get-ChildItem -LiteralPath $suitesRoot -Directory -Force) {
    if ($directory.Name -cnotin $registered.Name -and
        ((Test-Path -LiteralPath "$($directory.FullName)/run.ps1") -or
         (Test-Path -LiteralPath "$($directory.FullName)/cases"))) {
        throw "No direct suite.psd1 registers the coordinator or cases in $($directory.FullName)."
    }
}
foreach ($suite in $registered) {
    $folder = Join-Path $suite.Root 'cases'
    if (!(Test-Path -LiteralPath $folder -PathType Container)) { continue }
    foreach ($file in Get-ChildItem -LiteralPath $folder -Recurse -File -Filter '*.ps1' -Force) {
        if ($file.FullName -cnotin $suite.Cases.File) {
            throw "Unregistered case in $($suite.Name) at $($file.FullName)."
        }
    }
}
# Check legacy inventories independently of the runner and its selected subset.
$inventory = Get-Inventory
$known = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($name in $inventory.RequiredSuites) {
    if (!$known.Add($name) -or $name -cnotin $registered.Name) {
        throw "Missing or repeated required suite $name."
    }
}
if (!$known.Count) { throw 'Expected the migrated suite baseline.' }
foreach ($id in 'layout','discovery','verification-contract') {
    $expected = @($inventory.Suites | Where-Object Id -ceq $id)
    $actual = @($registered | Where-Object Name -ceq $id)
    if ($expected.Count -ne 1 -or $actual.Count -ne 1 -or $expected[0].State -cne 'current' -or
        @(Compare-Cases $expected[0].Cases $actual[0].Cases.Id).Count) {
        throw "Registration for $id differs from expected.psd1."
    }
}
