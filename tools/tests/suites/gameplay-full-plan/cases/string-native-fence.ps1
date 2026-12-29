param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Journal.Rows[0].fences[0]='4280'
MustRefuse 'string native fence' 'display settings fences' {Confirm-ToySettings $f}
