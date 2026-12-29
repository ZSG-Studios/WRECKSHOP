param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../settings.ps1"
$f = New-DisplaySettingsFixture
$f.Journal.Rows[0].result = @('accepted')
Assert-DisplayRefusal { Confirm-LiveFullDisplaySettingsEvidence @f } 'refused or malformed'
'PASS: array native acceptance'
