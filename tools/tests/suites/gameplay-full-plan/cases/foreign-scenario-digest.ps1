param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Journal.Rows[0].scenarioSha256='E'*64
MustRefuse 'foreign scenario digest' 'independently reviewed verdict' {Confirm-ToySettings $f}
