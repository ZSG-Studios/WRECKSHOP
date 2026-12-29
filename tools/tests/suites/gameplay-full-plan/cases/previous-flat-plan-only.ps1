param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../bridge.ps1"
MustRefuse 'previous flat plan only' 'Full Plan and Application components' {
    $flat=Get-EnvelopeBytes $envelope
    ConvertTo-FullDisplayNormalizationReview $flat (Get-PK39Sha256 $flat) $planBytes $launch
}
