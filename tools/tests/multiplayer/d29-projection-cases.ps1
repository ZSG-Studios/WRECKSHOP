#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../suites/gameplay-common.ps1"
$rows = @((& "$PSScriptRoot/../suites/gameplay-d29/run.ps1").Cases.Value)
Assert-GameplayOrder 'gameplay-d29' @(
    'PASS d29-FullDisplay-exact-projection'
    'PASS d29-FullDisplay-case-binding'
    'PASS d29-AddonDenial-exact-projection'
    'PASS d29-AddonDenial-case-binding'
    'PASS d29-stock-and-map-are-distinct'
) $rows
$rows
