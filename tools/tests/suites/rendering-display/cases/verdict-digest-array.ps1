param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../settings.ps1"
$f = New-DisplaySettingsFixture
$f.Application.Event.requestSha256 = @('B' * 64)
Assert-DisplayRefusal { Confirm-LiveFullDisplaySettingsEvidence @f } 'original request bytes'
'PASS: array verdict request digest'
