param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Expected='Missing replacement retirement before timeout'; Change={param($e) $e.NativeExpiry.Journal.Rows[1].Remove('nativePoint')}}
Assert-NativeDisproof $case
[pscustomobject]@{Id='absent-native-point'; Expected=$case.Expected}
