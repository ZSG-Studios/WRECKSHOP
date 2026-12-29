param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../settings.ps1"
$f = New-DisplaySettingsFixture
$f.Application.Event.kind = @('fullDisplaySettingsApplication')
Assert-DisplayRefusal { Confirm-LiveFullDisplaySettingsEvidence @f } 'original request bytes'
'PASS: array verdict kind'
