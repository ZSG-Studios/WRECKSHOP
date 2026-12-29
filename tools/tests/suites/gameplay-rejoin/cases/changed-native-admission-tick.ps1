param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Expected='Native expiry events differ from the observed rejoin timing'; Change={param($e) $e.NativeExpiry.Journal.Rows[2].tick=3201}}
Assert-NativeDisproof $case
[pscustomobject]@{Id='changed-native-admission-tick'; Expected=$case.Expected}
