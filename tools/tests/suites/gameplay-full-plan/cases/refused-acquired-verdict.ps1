param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Application.Event.status='refused'
MustRefuse 'refused acquired verdict' 'not accepted' {Confirm-ToySettings $f}
