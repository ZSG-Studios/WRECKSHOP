param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Expected='Unsupported exact snapshot schema or domain'; Change={param($e) $e.NativeExpiry.Claim.Schema=1}}
Assert-NativeDisproof $case
[pscustomobject]@{Id='wrong-snapshot-schema'; Expected=$case.Expected}
