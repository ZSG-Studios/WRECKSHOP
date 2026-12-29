param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Journal.Header.process=101
MustRefuse 'foreign captured Host' 'original Host capture' {Confirm-ToySettings $f}
