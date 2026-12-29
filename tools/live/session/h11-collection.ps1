# Original H11 collection on existing supervisor operations only. No independent review is resolved here.
function Invoke-LiveH11OriginalCollection($Context,$Scenario,$Pins) {
 $d=$Context.H11StartupData
 if($Context.mode -cne 'H11' -or !$d -or $Context.children.Count -ne 1 -or
    $Context.children[0].record.role -cne 'Host' -or $Context.children[0].record.attempt -ne 1 -or
    $Context.children[0].record.identity -ne $d.Selection.HostProcess){throw 'Original H11 Host allocation unavailable.'}
 $observed=Wait-LiveAnchorSource $Context
 if($observed -isnot [long] -or $observed -le 0 -or $observed -ge 1800){throw 'Original H11 Host observation missed the fixed exercise.'}
 if($Scenario.MinimumAnchorLeadTicks -isnot [int] -or $Scenario.MinimumAnchorLeadTicks -ne 300){throw 'Original H11 stock input lead differs.'}
 # PH49 pre-offer interval: freeze stock anchor before A; actual recovery still needs independent proof.
 $anchor=[long][Math]::Max(2726L,[long]($observed+$Scenario.MinimumAnchorLeadTicks))
 # Reuse the frozen planner/materializer; execute no Full controls, other clients or Full oracle.
 $stock=New-LiveScenarioPlan -Scenario $Scenario -Pins $Pins -ScratchDirectory $Context.paths.testing -AnchorTick $anchor
 $starts=@($stock.Steps|Where-Object {$_.Action -ceq 'Start' -and $_.Role -ceq 'A' -and $_.Attempt -eq 1})
 $baselines=@($stock.Steps|Where-Object {$_.Action -ceq 'Wait' -and $_.Signal -ceq 'a-baseline'})
 $tail=@($stock.Signals.Values|Where-Object {$_.Kind -ceq 'ConfirmedTick' -and $_.SourceRole -ceq 'Host'}|ForEach-Object {[long]$_.Tick}|Sort-Object)
 if($starts.Count -ne 1 -or $baselines.Count -ne 1 -or !$tail.Count -or $tail[-1] -le 1800){throw 'Original H11 stock A input or recovery tail unavailable.'}
 $input=$starts[0];$baseSignal=$stock.Signals[$baselines[0].Signal]
 if($baseSignal.Kind -cne 'FirstBaseline' -or $baseSignal.SourceRole -cne 'A'){throw 'Original H11 stock baseline differs.'}
 $before=[long][Math]::Min([long]$baseSignal.ByTick,1799L)
 $final=[long]$tail[-1]
 $plan=@{SchemaVersion=1;Mode='H11';ScenarioSha256=$Pins.ScenarioSha256;AnchorTick=$anchor;
   OpenSeconds=30;AlignedTick=1800;StockParticipant='A:1';ScriptSha256=$input.ScriptSha256;
   BaselineBeforeTick=$before;FinalAuthorityTick=$final;SetupReviewRef=$d.Selection.SetupReviewRef;
   Steps=@(@{Action='Start';Role='Host';Attempt=1},@{Action='Start';Role='A';Attempt=1;Script=$input.Script;ScriptSha256=$input.ScriptSha256},
     @{Action='Wait';Signal='h11-original-a-baseline'},@{Action='Wait';Signal='h11-original-stock-recovery-tail'},
     @{Action='Stop';Role='A';Mode='Clean'},@{Action='Stop';Role='Host';Mode='Clean'})}
 $planDigest=Write-LiveMaterializedPlan $plan $Context.paths.validation
 Start-LiveSessionClient $Context A $input.Player 1 $input.Script $input.ScriptSha256
 Wait-LiveSignal $Context 'h11-original-a-baseline' @{Kind='FirstBaseline';SourceRole='A';ByTick=$before}
 $baseline=$Context.phases[$Context.phases.Count-1]
 $hostAfter=Get-LiveHostTick $Context
 if($hostAfter -isnot [long] -or $hostAfter -ge 1800 -or $baseline.tick -ge 1800 -or
    $baseline.process -ne $d.Selection.ClientAProcess){throw 'Original H11 A baseline did not precede the fixed exercise.'}
 $seconds=Get-LivePreStartWaitSeconds $hostAfter $final
 Wait-LiveSignal $Context 'h11-original-stock-recovery-tail' @{Kind='ConfirmedTick';SourceRole='Host';Tick=$final} -Seconds $seconds
 Stop-LiveRole $Context A Clean
 Stop-LiveRole $Context Host Clean
 $Context.H11Collection=@{Status='PendingIndependentClosedEvidence';PreliminaryTickBoundsOnly=$true;OriginalBaseline=$baseline;
   HostTickAfterBaseline=$hostAfter;ScriptSha256=$input.ScriptSha256;OpenSeconds=30;AlignedTick=1800;
   LifetimeReview=$null;SharedScopeReview=$null}
 @{Plan=$plan;PlanSha256=$planDigest;AnchorSourceTick=$observed;AnchorLeadTicks=([long]($anchor-$observed));AnchorTick=$anchor}
}
function Get-LiveH11ClosedSourceInventory($Context) {
 $d=$Context.H11StartupData
 if(!$d -or !$Context.H11Collection -or $Context.children.Count -ne 2){throw 'Original H11 collection incomplete.'}
 $original=@{}
 foreach($role in 'Host','A'){
  $xs=@($Context.children|Where-Object {$_.record.role -ceq $role -and $_.record.attempt -eq 1})
  if($xs.Count -ne 1){throw 'Original H11 role reused or absent.'}
  $c=$xs[0];$r=$c.record;$expected=if($role -ceq 'Host'){$d.Selection.HostProcess}else{$d.Selection.ClientAProcess}
  if($r.identity -ne $expected -or $r.stop -cne 'Clean' -or $r.exit -isnot [int] -or $r.exit -ne 0 -or
     $r.exitTimeStatus -cne 'observed' -or $c.pumps.Count -ne 2 -or $c.streams.Count -ne 2){throw 'Original H11 clean role closure unavailable.'}
  foreach($pump in $c.pumps){if(!$pump.IsCompleted -or $pump.IsCanceled -or $pump.IsFaulted){throw 'Original H11 stream drain unavailable.'}}
  $original[$role]=$r
 }
 # These are original assigned source LOCATIONS, not accepted bytes, digests, EOF proof or domain review.
 @{Status='ClosedSourceInventoryPendingIndependentByteReview';Run=$Context.identity;Session=$Context.identity;
   HostProcess=$original.Host.identity;ClientAProcess=$original.A.identity;
   Sources=@{Update=($original.Host.trace+'.updates.jsonl');Authority=$original.Host.authority;
     Client=$original.A.trace;Extraction=$original.A.log};LifetimeReview=$null;SharedScopeReview=$null}
}