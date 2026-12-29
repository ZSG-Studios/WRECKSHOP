param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Journal.Rows[0].bEpoch=3
MustRefuse 'native settings for another B epoch' 'independently reviewed verdict' {Confirm-ToySettings $f}
