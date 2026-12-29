param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../bridge.ps1"
MustRefuse 'unreviewed Application substitution' 'differs from the independent pin' {
    $foreign=New-DisplaySettingsFixture; $foreign.Application.Event.tick++
    $bad=Get-EnvelopeBytes @{Plan=$envelope;Application=$foreign.Application}
    ConvertTo-FullDisplayNormalizationReview $bad $externalPin $planBytes $launch
}
