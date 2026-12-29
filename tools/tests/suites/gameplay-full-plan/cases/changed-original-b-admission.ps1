param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f=New-DisplaySettingsFixture
$f.Journal.Rows[0].admissionSequence=5
MustRefuse 'changed original B admission' 'independently reviewed verdict' {Confirm-ToySettings $f}
