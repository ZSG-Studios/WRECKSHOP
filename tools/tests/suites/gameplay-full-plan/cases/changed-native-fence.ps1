param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Journal.Rows[0].fences[0]++
MustRefuse 'changed native fence' 'independently reviewed verdict' {Confirm-ToySettings $f}
