param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../bridge.ps1"
MustRefuse 'repinned annotated wake swap' 'independently reconstructed plan differs' {
    $newPlan=ConvertFrom-Json -InputObject ($utf.GetString($planBytes)) -AsHashtable
    $newPlan.FullDisplay.Requests[0].WakeTick++
    $annotation=Get-EnvelopeBytes $newPlan
    $mutated=([hashtable]$envelope).Clone(); $mutated.PlanSha256=Get-PK39Sha256 $annotation
    $newEnvelope=Get-EnvelopeBytes @{Plan=$mutated;Application=(New-DisplaySettingsFixture).Application}
    $fakeLaunch=$launch.Clone();$fakeClosed=$closed.Clone()
    $fakeLaunch.materializedPlanSha256=$mutated.PlanSha256;$fakeClosed.materializedPlanSha256=$mutated.PlanSha256
    $payload=ConvertTo-FullDisplayNormalizationReview $newEnvelope (Get-PK39Sha256 $newEnvelope) $annotation $fakeLaunch
    Open-LiveFullDisplayReview $fakeLaunch $fakeClosed $newPlan $payload.FullDisplayReview
}
