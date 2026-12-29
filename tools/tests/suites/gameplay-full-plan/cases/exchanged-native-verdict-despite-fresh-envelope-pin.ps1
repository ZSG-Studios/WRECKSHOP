param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../bridge.ps1"
MustRefuse 'exchanged native verdict despite fresh envelope pin' 'original Host capture' {
    $foreign=New-DisplaySettingsFixture; $foreign.Application.AuthorityHeader.process++
    $bad=Get-EnvelopeBytes @{Plan=$envelope;Application=$foreign.Application}
    $typed=ConvertTo-FullDisplayNormalizationReview $bad (Get-PK39Sha256 $bad) $planBytes $launch
    $input=Open-LiveFullDisplayReview $launch $closed $plan $typed.FullDisplayReview
    Confirm-LiveFullDisplaySettingsEvidence $input.Application $applicationFixture.Binding $applicationFixture.Journal
}
