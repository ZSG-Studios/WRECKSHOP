param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Journal.Rows[1].sequence=5
MustRefuse 'schedule before approval' 'precede scheduling' {Confirm-ToySettings $f}
