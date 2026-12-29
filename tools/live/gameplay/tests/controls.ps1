#Requires -Version 7.2
param([Parameter(Mandatory)][string]$Scratch)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../readers.ps1"
& "$PSScriptRoot/../paired-verdict/cases.ps1" -Scratch $Scratch
'Closed-source projection controls passed'
& "$PSScriptRoot/../occurrence-closure/cases.ps1"
& "$PSScriptRoot/../paired-verdict/joint.ps1"
'Terminal and occurrence controls passed'
& "$PSScriptRoot/original-pair.ps1"
& "$PSScriptRoot/terminal-order.ps1"
& "$PSScriptRoot/retained.ps1"
& "$PSScriptRoot/baselines.ps1"
