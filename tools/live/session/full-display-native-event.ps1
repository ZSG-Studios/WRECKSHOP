# Pure mapping only. Inputs are original released public data, never acquired here.
function Convert-Db100FullDisplayNativeEvent {
 param([Collections.IDictionary]$Request,[string]$RequestSha256,[Collections.IDictionary]$AuthorityHeader,
       [Collections.IDictionary]$NativeRow,[Collections.IDictionary]$NativeVerdict)
 if(!$NativeRow -or !$NativeVerdict){throw 'Persisted native row or actual returned verdict unavailable'}
 if($Request.anchorLeadTicks -ne 2700 -or [decimal]$Request.anchorSource.tick+2700 -ne $Request.expected.anchor){throw 'Frozen original lead differs from native Full2700'}
 if($AuthorityHeader.kind -cne 'authorityCapture' -or $AuthorityHeader.schemaVersion -ne 1 -or $NativeRow.kind -cne 'viewerDisplaySettings'){throw 'Wrong original native capture or event kind'}
 foreach($n in 'runId','sessionId','process'){$null=Get-LiveViewerDisplayInteger $AuthorityHeader[$n] 'original capture identity'}
 $identity=$NativeVerdict.identity
 foreach($n in 'run_id','session_id','process'){$null=Get-LiveViewerDisplayInteger $identity[$n] 'actual verdict identity'}
 if(!$identity -or $identity.role -cne 'authority' -or $identity.run_id -ne $AuthorityHeader.runId -or $identity.session_id -ne $AuthorityHeader.sessionId -or $identity.process -ne $AuthorityHeader.process){throw 'Actual native verdict capture identity differs'}
 if($NativeRow.result -cnotin 'accepted','refused'){throw 'Unknown native Full result'}
 foreach($n in 'sequence','tick','admissionSequence','anchorSourceSequence'){$null=Get-LiveViewerDisplayInteger $NativeRow[$n] "Native row $n"}
 if($NativeRow.sequence -ne (Get-LiveViewerDisplayInteger $NativeVerdict.sequence 'actual verdict sequence') -or $NativeRow.tick -ne (Get-LiveViewerDisplayInteger $NativeVerdict.tick 'actual verdict tick')){throw 'Persisted row and actual verdict order differ'}
 foreach($pin in @(@('sourceSha256','source_sha256',$RequestSha256),@('scenarioSha256','scenario_sha256',$Request.scenarioSha256))){
  if($pin[2] -cnotmatch '\A[0-9A-F]{64}\z' -or $NativeRow[$pin[0]] -cne $pin[2] -or $NativeVerdict[$pin[1]] -cne $pin[2]){throw 'Native request/scenario source differs'}
 }
 if($NativeRow.admissionSequence -ne $Request.admission.sequence -or $NativeRow.anchorSourceSequence -ne $Request.anchorSource.sequence){throw 'Native original B/base references differ'}
 $event=[ordered]@{kind='fullDisplaySettingsApplication';sequence=$NativeRow.sequence;tick=$NativeRow.tick;
  requestSha256=$NativeRow.sourceSha256;scenarioSha256=$NativeRow.scenarioSha256;
  admissionSequence=$NativeRow.admissionSequence;anchorSourceSequence=$NativeRow.anchorSourceSequence;status=$NativeRow.result}
 if($NativeRow.result -ceq 'accepted'){
  if($NativeVerdict.outcome.kind -cne 'Ok' -or $NativeVerdict.outcome.accepted -isnot [Collections.IDictionary]){throw 'Retained native accepted state missing'}
  $actual=$NativeVerdict.outcome.accepted
  if([object]::ReferenceEquals($actual,$Request.expected)){throw 'Request shadow is not native retained acceptance'}
  foreach($n in 'bPeer','bEpoch','viewer'){$null=Get-LiveViewerDisplayInteger $NativeRow[$n] 'native original B'}
  if($NativeRow.bPeer -ne $Request.admission.peer -or $NativeRow.bEpoch -ne $Request.admission.epoch -or $NativeRow.viewer -ne $Request.admission.player){throw 'Native original B differs'}
  foreach($p in @(@('viewer','viewer_b'),@('anchorTick','anchor'))){if((Get-LiveViewerDisplayInteger $NativeRow[$p[0]] 'native accepted value') -ne (Get-LiveViewerDisplayInteger $actual[$p[1]] 'retained native value')){throw 'Persisted accepted values differ from retained state'}}
  foreach($p in @(@('triggerTicks','trigger_ticks'),@('fences','fences'))){
   $rowValues=@($NativeRow[$p[0]]|ForEach-Object{Get-LiveViewerDisplayInteger $_ 'native window'})
   $actualValues=@($actual[$p[1]]|ForEach-Object{Get-LiveViewerDisplayInteger $_ 'retained window'})
   if($rowValues.Count -ne 3 -or $actualValues.Count -ne 3 -or ($rowValues -join '|') -cne ($actualValues -join '|')){throw 'Persisted accepted windows differ'}
  }
  $event.accepted=$actual
 }else{
  if($NativeVerdict.outcome.kind -cne 'Err' -or $NativeRow.reason -isnot [string] -or !$NativeRow.reason -or $NativeRow.reason -cne $NativeVerdict.outcome.reason -or $NativeVerdict.outcome.Contains('accepted')){throw 'Actual native refusal differs'}
  $event.reason=$NativeRow.reason
 }
 # Preserve native origins alongside normalization; neither is replaced by this label.
 [ordered]@{Event=$event;NativeRow=$NativeRow;NativeVerdict=$NativeVerdict;AuthorityHeader=$AuthorityHeader}
}
function Confirm-Db100FullDisplayNativeEvent {
 param([Collections.IDictionary]$Request,[string]$RequestSha256,[Collections.IDictionary]$AuthorityHeader,
       [Collections.IDictionary]$NativeRow,[Collections.IDictionary]$NativeVerdict)
 $mapped=Convert-Db100FullDisplayNativeEvent $Request $RequestSha256 $AuthorityHeader $NativeRow $NativeVerdict
 $confirmed=Confirm-LiveFullDisplayApplicationEvent $Request $RequestSha256 $AuthorityHeader $mapped.Event
 [ordered]@{Confirmed=$confirmed;NativeEvidence=$mapped}
}

