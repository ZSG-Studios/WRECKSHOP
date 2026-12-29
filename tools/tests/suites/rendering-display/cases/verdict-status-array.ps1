param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../settings.ps1"
$f = New-DisplaySettingsFixture
$f.Application.Event.status = @('accepted')
Assert-DisplayRefusal { Confirm-LiveFullDisplaySettingsEvidence @f } 'not accepted'
'PASS: array acquired verdict'
