#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$bad=$legs.zero.Clone()
$bad.Remove('Launch')
Expect-SH29Failure 'zero missing closed Launch file or independent SHA256' {New-SH29Leg zero $bad}
[pscustomobject]@{ Checked='zero-reject-missing-launch-descriptor' }
