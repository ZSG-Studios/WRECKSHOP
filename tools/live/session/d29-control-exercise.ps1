# Data-only reviewed case projection. Never starts, controls, grants or admits anything.
function Select-LiveD29ControlExercise {
 param([Parameter(Mandatory)][ValidateSet('FullDisplay','AddonDenial')][string]$Case,
       [Parameter(Mandatory)][hashtable]$Scenario,[Parameter(Mandatory)][hashtable]$OriginalPlan)
 if($Case -cnotin @('FullDisplay','AddonDenial')){throw 'Original exact D29 case differs.'}
 $split=Get-LiveD29SplitSchedule $Scenario $OriginalPlan
 $original=@('addon-disabled','movement-denied','position-hidden','contact-hidden','grants-restored','expired-generation','bad-second-command','bad-worker-reply','worker-interrupted','fresh-worker-control')
 $offsets=@(1120,1200,1280,1360,1440,1520,1600,1680,1760,1840)
 $controls=@($OriginalPlan.Steps|Where-Object Action -CEQ 'Control')
 if($controls.Count -ne 10 -or ($controls.Control -join '|') -cne ($original -join '|')){throw 'Original frozen operation sequence differs.'}
 for($i=0;$i -lt 10;$i++){
  if($controls[$i].Role -cne 'Host' -or $controls[$i].Provider -cne 'Daybreak' -or
     $controls[$i].BeforeTick -ne (Get-LiveScenarioTick $OriginalPlan.AnchorTick $offsets[$i])){throw 'Original operation scope or deadline differs.'}
 }
 # A detached authored plan is metadata, never a source observation or permission.
 $plan=[Management.Automation.PSSerializer]::Deserialize([Management.Automation.PSSerializer]::Serialize($OriginalPlan,32))
 if($Case -ceq 'FullDisplay'){
  $steps=[Collections.Generic.List[object]]::new();$inserted=0
  foreach($step in $split.Display.Steps){
   $copy=[Management.Automation.PSSerializer]::Deserialize([Management.Automation.PSSerializer]::Serialize($step,12))
   $steps.Add($copy)
   if($copy.Action -ceq 'Wait' -and $copy.Signal -ceq 'movement-denied'){
    $resume=@{}+$controls[4]
    # Same existing operation, same ceiling and next-Collect semantics, distinct display leg.
    $resume.BeforeTick=$split.Display.ResumeMovementBeforeTick
    $steps.Add($resume);$inserted++
   }
  }
  if($inserted -ne 1){throw 'Original display movement-resume phase differs.'}
  $plan.Steps=$steps.ToArray()
  $plan.ProtectedControls=@($plan.Steps|Where-Object Action -CEQ 'Control'|ForEach-Object Control)
  $plan.FullDisplay=$split.Display.Schedule
  $variant='D29Display'
  $needed=@('actual original grants-restored receipt before +1280','native per-player presentation at original wakes/fences','real contact tuple and validated acknowledgement at +1361 or its real subsequent offer','one genuine A cue and no B cue','all original public 25/44 checkpoints and other adverse cases')
 } else {
  $variant='AddonDenial'
  $needed=@('original ten applied native operations and original deadlines','actual addon X/contact denial input and matched result','no acknowledgement/cue for denied contact','genuine original restoration with no historical replay','all original negative cases')
 }
 $plan.D29Exercise=$Case
 $ops=@($plan.Steps|Where-Object Action -CEQ 'Control')
 [ordered]@{Case=$Case;NativeVariant=$variant;OperationNames=@($ops.Control);BeforeTicks=@($ops.BeforeTick);Plan=$plan;
   PublicSchedule=if($Case -ceq 'FullDisplay'){$split.Display.Schedule}else{$null};RequiredOriginalEvidence=$needed;
   ClaimsOnly=$true;Readiness='HeldNativeCaseBindingUnverified';RequiresIndependentOriginalSelection=$true}
}
function Get-LiveD29SelectedOperation($Exercise,$Ordinal) {
 if($Exercise -isnot [Collections.IDictionary] -or $Exercise.Case -cnotin @('FullDisplay','AddonDenial') -or
    ($Ordinal -isnot [int] -and $Ordinal -isnot [long]) -or $Ordinal -le 0 -or $Ordinal -gt $Exercise.OperationNames.Count){throw 'Reviewed original case operation unavailable.'}
 $expected=if($Exercise.Case -ceq 'FullDisplay'){@('addon-disabled','movement-denied','grants-restored','expired-generation','bad-second-command','bad-worker-reply','worker-interrupted','fresh-worker-control')}else{@('addon-disabled','movement-denied','position-hidden','contact-hidden','grants-restored','expired-generation','bad-second-command','bad-worker-reply','worker-interrupted','fresh-worker-control')}
 if(($Exercise.OperationNames -join '|') -cne ($expected -join '|')){throw 'Original selected operation list changed.'}
 $offsets=if($Exercise.Case -ceq 'FullDisplay'){@(1120,1200,1280,1520,1600,1680,1760,1840)}else{@(1120,1200,1280,1360,1440,1520,1600,1680,1760,1840)}
 $rows=@($Exercise.Plan.Steps|Where-Object Action -CEQ 'Control')
 if($Exercise.BeforeTicks.Count -ne $offsets.Count -or $rows.Count -ne $offsets.Count){throw 'Original selected control inventory changed.'}
 for($i=0;$i -lt $offsets.Count;$i++){
  $before=Get-LiveScenarioTick $Exercise.Plan.AnchorTick $offsets[$i]
  if($Exercise.BeforeTicks[$i] -ne $before -or $rows[$i].BeforeTick -ne $before -or
     $rows[$i].Control -cne $expected[$i] -or $rows[$i].Role -cne 'Host' -or $rows[$i].Provider -cne 'Daybreak'){throw 'Original selected deadline or actor changed.'}
 }
 $expected[$Ordinal-1]
}
