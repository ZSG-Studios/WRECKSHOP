param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Journal.Rows+=@($f.Journal.Rows[0])
MustRefuse 'duplicate native settings' 'Missing or duplicate' {Confirm-ToySettings $f}
