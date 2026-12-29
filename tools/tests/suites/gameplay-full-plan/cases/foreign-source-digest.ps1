param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Journal.Rows[0].sourceSha256='E'*64
MustRefuse 'foreign source digest' 'independently reviewed verdict' {Confirm-ToySettings $f}
