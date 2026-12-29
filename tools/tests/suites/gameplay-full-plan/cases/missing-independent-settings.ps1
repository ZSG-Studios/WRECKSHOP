param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Application=$null
MustRefuse 'missing independent settings' 'Missing independently reviewed' {Confirm-ToySettings $f}
