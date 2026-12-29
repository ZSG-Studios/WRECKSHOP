param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../bridge.ps1"
MustRefuse 'closed annotation byte swap' 'Materialized Full plan bytes differ' {
    $newPlan=ConvertFrom-Json -InputObject ($utf.GetString($planBytes)) -AsHashtable
    $newPlan.FullDisplay.Requests[0].WakeTick++
    $annotation=Get-EnvelopeBytes $newPlan
    ConvertTo-FullDisplayNormalizationReview $bytes $externalPin $annotation $launch
}
