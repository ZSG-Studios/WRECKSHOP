param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Expected='Claim substitutes exact bits under a journal reference'; Change={param($e) $e.NativeExpiry.Claim.DeadlineBits='4027000000000000'}}
Assert-NativeDisproof $case
[pscustomobject]@{Id='substituted-deadline-bits'; Expected=$case.Expected}
