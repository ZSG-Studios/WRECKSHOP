param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Binding.Sources.AnchorLeadTicks=2701
MustRefuse 'changed original lead' '2700-tick anchor lead' {Confirm-ToySettings $f}
