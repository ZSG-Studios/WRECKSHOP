param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../bridge.ps1"
MustRefuse 'extra PlanBytes field' 'Expected independently reviewed Full plan' {
    $bad=([hashtable]$envelope).Clone(); $bad.PlanBytes=$planBytes
    $mutated=Get-EnvelopeBytes @{Plan=$bad;Application=(New-DisplaySettingsFixture).Application}
    ConvertTo-FullDisplayNormalizationReview $mutated (Get-PK39Sha256 $mutated) $planBytes $launch
}
