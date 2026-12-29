param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Journal.Rows[0].tick=4240;$f.Application.Event.tick=4240
MustRefuse 'approval after first wake' 'wake window' {Confirm-ToySettings $f}
