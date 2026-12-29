param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../bridge.ps1"
MustRefuse 'wrong independently supplied review digest' 'differs from the independent pin' {
    ConvertTo-FullDisplayNormalizationReview $bytes ('9'*64) $planBytes @{}
}
