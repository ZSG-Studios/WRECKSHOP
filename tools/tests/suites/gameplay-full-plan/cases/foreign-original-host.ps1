param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Application.AuthorityHeader.process=101
MustRefuse 'foreign original Host' 'original Host capture' {Confirm-ToySettings $f}
