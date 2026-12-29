param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Proof='crash-rejoin-inside-timeout'; Expected='Missing replacement retirement before timeout'; Change={
        param($e)
        $e.NativeExpiry.Claim.AdmissionBits = $e.NativeExpiry.Claim.DeadlineBits
        $e.NativeExpiry.Journal.Rows[2].nativePoint.bits = $e.NativeExpiry.Claim.DeadlineBits
    }}
Assert-LegacyDisproof $case
[pscustomobject]@{Id='admission-at-deadline'; Proof=$case.Proof; Expected=$case.Expected}
