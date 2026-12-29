param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Journal.Rows[0].result='refused'
MustRefuse 'refused native settings' 'positive integer|refused or malformed' {Confirm-ToySettings $f}
