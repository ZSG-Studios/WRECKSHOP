param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Journal.Rows[0].anchorTick++
MustRefuse 'changed native anchor' 'independently reviewed verdict' {Confirm-ToySettings $f}
