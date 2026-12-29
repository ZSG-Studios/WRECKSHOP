param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Expected='Native expiry evidence differs from the observed rejoin binding'; Change={param($e) $e.NativeExpiry.Binding.NewProcess=99}}
Assert-NativeDisproof $case
[pscustomobject]@{Id='foreign-native-process'; Expected=$case.Expected}
