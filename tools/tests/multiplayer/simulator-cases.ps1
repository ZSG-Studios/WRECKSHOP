#Requires -Version 7.2
[CmdletBinding()]
param([switch] $Offline)

$ErrorActionPreference = 'Stop'

if (!$Offline -or !$IsWindows -or $null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process')) {
    throw 'Use --offline test-live-simulator on the primary Windows workspace.'
}
$report = & "$PSScriptRoot/../suites/gameplay-simulator/run.ps1" -Legacy
if ($report.Suite -cne 'gameplay-simulator' -or $report.Scope -cne 'suite' -or
    $report.Result -cne 'pass' -or $report.Cases.Count -ne 12) {
    throw 'Incomplete simulator suite receipt.'
}
