param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../receipt.ps1"
MustRefuse 'wrong independently supplied receipt digest' 'reviewed materialization receipt bytes' {
    $bad=$reviewedInputs.Clone()
    $bad.ReviewReceiptSha256='9'*64
    New-LiveFullDisplayReviewInput $bad
}
