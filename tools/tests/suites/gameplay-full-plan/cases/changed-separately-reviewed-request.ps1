param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Application.Request.admission.epoch=3
MustRefuse 'changed separately reviewed request' 'original B and anchor sources' {Confirm-ToySettings $f}
