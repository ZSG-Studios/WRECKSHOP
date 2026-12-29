param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Expected='Missing replacement retirement before timeout'; Change={
        param($e)
        $e.NativeExpiry.Claim.RetirementBits=$e.NativeExpiry.Claim.DeadlineBits
        $e.NativeExpiry.Claim.AdmissionBits=$e.NativeExpiry.Claim.DeadlineBits
        $e.NativeExpiry.Journal.Rows[1].nativePoint.bits=$e.NativeExpiry.Claim.DeadlineBits
        $e.NativeExpiry.Journal.Rows[2].nativePoint.bits=$e.NativeExpiry.Claim.DeadlineBits
    }}
Assert-NativeDisproof $case
[pscustomobject]@{Id='both-events-at-deadline'; Expected=$case.Expected}
