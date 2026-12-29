#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../suites/gameplay-common.ps1"
$report = & "$PSScriptRoot/../suites/gameplay-full-plan/run.ps1"
if ($report.Scope -cne 'suite' -or $report.Cases.Count -ne 70) { throw 'Incomplete Full plan inventory' }
foreach ($row in $report.Cases) {
    if ($row.Value -isnot [string] -or $row.Value -cnotmatch '^PASS:? ') { throw "Missing Full plan outcome at $($row.File)" }
    $row.Value
}
