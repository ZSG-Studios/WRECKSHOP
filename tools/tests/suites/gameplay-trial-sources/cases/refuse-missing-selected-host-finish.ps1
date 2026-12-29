#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
Expect-SH29Failure 'zero unavailable: Missing selected Host finish' { New-SH29GameplayTuple $legs "$root/out" }
[pscustomobject]@{ Checked='refuse-missing-selected-host-finish' }
