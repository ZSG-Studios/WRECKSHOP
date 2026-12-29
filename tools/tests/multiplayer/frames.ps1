#Requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $ValidationDirectory,
    [ValidateSet('Blank', 'A', 'B', 'BClean', 'BCrash', IgnoreCase = $false)] [string] $Role = 'Blank'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../suites/rendering-frames/review.ps1"
$report = Read-RoleFrameReport $ValidationDirectory $Role
$report | ConvertTo-Json -Depth 12
if ($report.Contains('frameControl') -and $report.frameControl.status -ceq 'unavailable') { exit 1 }
