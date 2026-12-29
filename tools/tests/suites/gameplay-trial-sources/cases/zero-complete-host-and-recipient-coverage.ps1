#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$leg='zero'
$part=New-SH29Leg $leg $legs[$leg]
$bundle=$part.Bundle
foreach ($role in 'Host','A','B') {
    if ($part.Projection.Coverage[$role].Count -ne 58) { throw 'Missing samples' }
}
[pscustomobject]@{ Checked='zero-complete-host-and-recipient-coverage' }
