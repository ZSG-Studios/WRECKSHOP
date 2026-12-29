param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../settings.ps1"
$f = New-DisplaySettingsFixture
$f.Application.Event.accepted.run = 9
Assert-DisplayRefusal { Confirm-LiveFullDisplaySettingsEvidence @f } 'missing or foreign'
'PASS: numeric accepted run'
