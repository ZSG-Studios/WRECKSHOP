#Requires -Version 7.2
# Keep the ordered observation transcript consumed by launch-fixtures.
$ErrorActionPreference = 'Stop'
$report = & "$PSScriptRoot/../suites/rendering-display/run.ps1" -LegacyReadiness
if ($report.Suite -cne 'rendering-display' -or $report.Scope -cne 'compatibility' -or
    $report.Result -cne 'pass' -or $report.Cases.Count -ne 13) {
    throw 'Expected the original 13 display readiness results'
}
$report.Cases.Label
