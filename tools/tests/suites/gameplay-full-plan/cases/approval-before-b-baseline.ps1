param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Binding.Audiences.B.BaselinePublication=7
MustRefuse 'approval before B baseline' 'after original B baseline' {Confirm-ToySettings $f}
