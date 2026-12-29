#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$bad=$legs.zero.Clone()
$bad.B=$legs.impaired.B
Expect-SH29Failure 'zero B original pin mismatch' { New-SH29Leg zero $bad }
[pscustomobject]@{ Checked='zero-reject-cross-leg-client-b-log' }
