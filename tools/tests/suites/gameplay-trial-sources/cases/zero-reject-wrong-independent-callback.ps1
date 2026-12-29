#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$bad=$legs.zero.Clone()
$ref=$f.References.zero
$ref.HostInputCollected.Sequences[0]=999999
$bad.References=Save-SH29Json 'wrong-callback-ordinal' $ref
Expect-SH29Failure 'Independent native Collect inventory differs' { New-SH29Leg zero $bad }
[pscustomobject]@{ Checked='zero-reject-wrong-independent-callback' }
