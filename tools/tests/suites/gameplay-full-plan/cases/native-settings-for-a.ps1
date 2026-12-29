param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Journal.Rows[0].viewer=71
MustRefuse 'native settings for A' 'independently reviewed verdict' {Confirm-ToySettings $f}
