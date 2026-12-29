param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../bridge.ps1"
MustRefuse 'absent independent Application' 'Missing independently reviewed Full Application' {
    $bad=Get-EnvelopeBytes @{Plan=$envelope;Application=$null}
    ConvertTo-FullDisplayNormalizationReview $bad (Get-PK39Sha256 $bad) $planBytes $launch
}
