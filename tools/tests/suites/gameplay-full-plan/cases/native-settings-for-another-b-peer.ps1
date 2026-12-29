param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Journal.Rows[0].bPeer=13
MustRefuse 'native settings for another B peer' 'independently reviewed verdict' {Confirm-ToySettings $f}
