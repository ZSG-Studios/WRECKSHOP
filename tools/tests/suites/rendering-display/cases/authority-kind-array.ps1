param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../settings.ps1"
$f = New-DisplaySettingsFixture
$f.Application.AuthorityHeader.kind = @('authorityCapture')
Assert-DisplayRefusal { Confirm-LiveFullDisplaySettingsEvidence @f } 'original Host capture'
'PASS: array authority kind'
