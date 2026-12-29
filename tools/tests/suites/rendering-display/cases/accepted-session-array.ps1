param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../settings.ps1"
$f = New-DisplaySettingsFixture
$f.Application.Event.accepted.session = @('9')
Assert-DisplayRefusal { Confirm-LiveFullDisplaySettingsEvidence @f } 'missing or foreign'
'PASS: array accepted session'
