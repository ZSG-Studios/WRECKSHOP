param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = 'FullDisplay'
. Initialize-D29Fixture
. Initialize-D29Projection
Assert-OriginalD29Plan
$control=@($actual.Plan.Steps|Where-Object Action -CEQ 'Control')
if($actual.Plan.Steps.Count -ne 44 -or $control.Count -ne 8 -or
    $control[2].Control -cne 'grants-restored' -or $control[2].BeforeTick -ne 5280 -or
    $independent.Expected.Samples.Count -ne 25 -or @($independent.Expected.Samples|ForEach-Object To).Count -ne 44){
    throw 'Display proof order, cutoff or oracle changed'
}
$launcher=@{mode='Full';anchorTick=$anchor;materializedPlanSha256=$sha}
$receipt=@{mode='Full';materializedPlanSha256=$sha}
$review=@{PlanBytes=$nativePlan;PlanSha256=$sha;OriginalPlan=$original;ControlExercise=$case}
$opened=Open-LiveFullDisplayReview $launcher $receipt $actual.Plan $review
if(!$opened.SplitDisplay -or $opened.Plan.Steps.Count -ne 44 -or
   $opened.BindingPlan.Steps.Count -ne 46 -or $original.Contains('FullDisplay') -or
   $opened.PlanSha256 -cne $sha){throw 'Split display execution and original binding were conflated'}
# Exercise the closed call through the real schedule guard. This minimal
# journal must stop at the absent original A, never satisfy display proof.
$launcher.sessionId=9
$launcher.anchorSourceTick=1300
$launcher.anchorLeadTicks=2700
$journal=@{
    Header=@{kind='authorityCapture';schemaVersion=1;runId=9;sessionId=9;process=100}
    Rows=@(
        @{kind='laneCommit';sequence=1;tick=1300;snapshotStatus='observed';snapshot=@{bodyId=17}}
        @{kind='viewerDisplaySettings';sequence=2}
    )
    Footer=@{attempted=2;written=2;droppedRecords=0}
}
$records=@{Host=@{identity=100};A=@{};B=@{}}
$cue=@(@{validatedWorkerReply=@{contact=$true};exchange=@{tick=$anchor+1376};workerProcess=103})
$read={Confirm-LiveFullDisplayTrace $opened $launcher $journal $records @{} $cue}
Assert-D29Refusal $read 'A original process'
$opened.BindingPlan=$opened.Plan
Assert-D29Refusal $read 'complete unannotated Full movement plan'
$review.ControlExercise='AddonDenial'
Assert-D29Refusal {Open-LiveFullDisplayReview $launcher $receipt $actual.Plan $review} 'control exercise'
"PASS d29-$case-exact-projection"
