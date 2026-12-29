param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Journal.Rows[0].anchorSourceSequence=2
MustRefuse 'changed original anchor source' 'independently reviewed verdict' {Confirm-ToySettings $f}
