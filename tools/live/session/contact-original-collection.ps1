# Selected original caller only. All operations use the existing supervised lifecycle.
# Consume only the original client cursors opened by the two baseline waits.
# A later confirmation may cover the endpoint. The closed reader still checks
# the actual delivery window and rejects missing or replayed cues.
function Read-LiveContactFinalCoverage($Cursor, $Record, [long]$FinalTick) {
 if (!$Cursor -or !$Record.baselineEpoch -or $Record.attempt -ne 1 -or $FinalTick -le 0) {
  throw 'Missing original contact baseline cursor.'
 }
 while ($Cursor.queued.Count) {
  $line=$Cursor.queued.Dequeue()
  $Cursor.line++
  $seen=Read-LiveTick $line $false
  if (!$seen) { continue }
  if ($seen.epoch -ne $Record.baselineEpoch -or $seen.baseline) {
   throw 'Original contact confirmation changed epoch or repeated baseline.'
  }
  if ($seen.tick -ge $FinalTick) {
   return @{signal="contact-$($Record.role)-through-final";role=$Record.role;attempt=$Record.attempt
    process=$Record.identity;log=$Record.log;line=$Cursor.line;tick=$seen.tick;epoch=$seen.epoch}
  }
 }
}

function Wait-LiveContactFinalCoverage($Context,[long]$FinalTick,[Diagnostics.Stopwatch]$Timer) {
 $pending=@{A=$true; B=$true}
 while ($pending.Count) {
  Assert-LiveTime $Context
  if ($Timer.Elapsed.TotalSeconds -ge 30) { throw 'Missing observed phase contact recipient final coverage' }
  $read=$false
  foreach ($role in @($pending.Keys)) {
   $record=$Context.active[$role].record
   if ($record.role -cne $role) { throw 'Missing original contact recipient.' }
   $cursor=$Context.cursors[$record.log]
   $phase=Read-LiveContactFinalCoverage $cursor $record $FinalTick
   if ($phase) {
    Assert-LiveTime $Context
    if ($Timer.Elapsed.TotalSeconds -ge 30) { throw 'Missing observed phase contact recipient final coverage' }
    $Context.phases.Add($phase)
    $pending.Remove($role)
   } elseif (Read-LiveLogLines $cursor) { $read=$true }
  }
  if ($pending.Count -and !$read) { Start-Sleep -Milliseconds 100 }
 }
}

function Invoke-LiveContactOriginalCollection($Context) {
 $observedTick=Wait-LiveAnchorSource $Context
 $originalHost=$Context.ContactDenialRetainedHostAnchor
 if(!$originalHost -or $originalHost.LaneCommit.Tick -ne $observedTick){throw 'Original retained Host lane source unavailable.'}
 $vectorPath="$PSScriptRoot/../../tests/multiplayer/contact-denial/expected.psd1"
 if((Get-FileHash -LiteralPath $vectorPath).Hash -cne $Context.ContactDenialStartupData.Selection.VectorSha256){throw 'Original independent vector changed.'}
 $vector=Import-PowerShellDataFile -LiteralPath $vectorPath
 if($observedTick -gt [long]::MaxValue-$vector.MinimumAnchorLeadTicks){throw 'Original anchor overflow.'}
 $anchor=[long]($observedTick+$vector.MinimumAnchorLeadTicks)
 $binding=Start-LiveContactDenialFromOriginalHost $Context $originalHost $anchor
 Wait-LiveSignal $Context 'contact-original-a-registration' @{Kind='ContactDenialOriginalA';SourceRole='A'}
 $r=$Context.ContactDenialObservedRoute
 if($r.Stage -cne 'BStarted'){throw 'Original passive B handoff unavailable.'}
 # Required baselines remain AFTER passive B starts. They are never B admission inputs.
 foreach($role in 'A','B'){
  Wait-LiveSignal $Context "contact-$role-first-baseline" @{Kind='FirstBaseline';SourceRole=$role;ByTick=$binding.Scenario.Plan.FirstOfferTick}
 }
 $finalTimer=[Diagnostics.Stopwatch]::StartNew()
 Wait-LiveSignal $Context 'contact-original-final' @{Kind='ConfirmedTick';SourceRole='Host';Tick=$binding.Scenario.Plan.FinalAuthorityTick} -Timer $finalTimer
 Wait-LiveContactFinalCoverage $Context $binding.Scenario.Plan.FinalAuthorityTick $finalTimer
 foreach($role in 'B','A','Host'){Stop-LiveRole $Context $role Clean}
 # Existing finally owns terminal/drain/cleanup. No independent review is resolved here.
 $plan=@{Mode='ContactDenial';AnchorTick=$anchor;Original=$binding.Scenario.Plan;Steps=@(
    @{Action='Start';Role='A';Attempt=1;Script=$r.APath;ScriptSha256=$binding.Scenario.Plan.ClientA.Sha256},
    @{Action='Start';Role='B';Attempt=1;Script=$null;ScriptSha256=$null})}
 @{Plan=$plan;AnchorSourceTick=$observedTick;AnchorLeadTicks=$vector.MinimumAnchorLeadTicks;
   AnchorTick=$anchor;CollectionState='PendingIndependentClosureReview'}
}
