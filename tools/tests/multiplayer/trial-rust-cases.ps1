#Requires -Version 7.2
[CmdletBinding()]
param([Parameter(Mandatory)][string] $Role, [switch] $Offline)
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/../suites/launch-trial-rust/run.ps1" -LegacyOutput -Inputs @{ Role = $Role; Offline = $Offline.IsPresent }
