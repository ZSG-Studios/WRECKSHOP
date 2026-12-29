param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Application.Event.tick++
MustRefuse 'forged acquired tick' 'independently reviewed verdict' {Confirm-ToySettings $f}
