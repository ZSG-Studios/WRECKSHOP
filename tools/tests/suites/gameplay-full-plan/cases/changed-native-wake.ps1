param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Journal.Rows[0].triggerTicks[0]++
MustRefuse 'changed native wake' 'independently reviewed verdict' {Confirm-ToySettings $f}
