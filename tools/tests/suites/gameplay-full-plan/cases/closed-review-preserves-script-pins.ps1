param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../bridge.ps1"
Assert-FullDisplayNormalizationRoute 'synthetic-envelope.json' $externalPin $launch $closed $plan
$opened=ConvertTo-FullDisplayNormalizationReview $bytes $externalPin $planBytes $launch
$review=$opened.FullDisplayReview
if ($opened.Expected.Samples.Count -ne 25 -or @($opened.Expected.Samples | ForEach-Object To).Count -ne 44 -or
    $review.OriginalPlan.Contains('FullDisplay') -or $review.OriginalPlan.Steps.Count -ne 46 -or
    (Get-PK39Sha256 $review.PlanBytes) -cne $envelope.PlanSha256 -or
    $review.OriginalPlan.AnchorTick -ne 3000 -or $review.OriginalPlan.Scripts.Count -ne 3) {
    throw 'Original PK39 inputs changed across the TI74 bridge.'
}
foreach ($key in 'A:1','B:1','B:2') {
    $reference=$receipt.Scripts[$key]
    $script=$review.OriginalPlan.Scripts[$key]
    if ($script.Path -cne $reference.Path -or $script.Sha256 -cne $reference.Sha256) {
        throw "Original script reference drift: $key"
    }
}
$result=Open-LiveFullDisplayReview $launch $closed $plan $review
if (($result.Schedule.Transitions.WakeOffset -join '/') -cne '1240/1320/1400' -or $result.PlanSha256 -cne $envelope.PlanSha256) {
    throw 'EV61 did not open the exact producer annotation.'
}
"PASS PK39 -> installed Full intake -> EV61; review=$externalPin plan=$($result.PlanSha256); 46 ordered steps; 25/44; A:1,B:1,B:2"
