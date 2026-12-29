param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Expected='Native expiry evidence differs from the observed rejoin binding'; Change={param($e) $e.NativeExpiry.Claim.RetirementRef=1}}
Assert-NativeDisproof $case
[pscustomobject]@{Id='substituted-retirement-ref'; Expected=$case.Expected}
