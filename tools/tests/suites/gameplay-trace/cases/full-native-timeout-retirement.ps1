param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$fullExpiry = New-FullExpiryTraceFixture
$verified = ConvertFrom-LiveTrace @fullExpiry
if ($verified.authority.Count -ne 5) { throw 'Full native timeout fixture lost a checkpoint' }
'full-native-timeout-retirement'
