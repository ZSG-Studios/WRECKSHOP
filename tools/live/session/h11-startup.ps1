# Dedicated H11 input selection, not an observation or Full alias.
function Resolve-LiveH11ReviewedInput($Pins) {
 $r=$Pins.H11StartupSelection
 $keys=@('SchemaVersion','Kind','ScenarioSha256','SourceSha256','HookSha256','SetupReviewRef','ScriptParticipant','OpenSeconds','AlignedTick')
 if($r -isnot [Collections.IDictionary] -or $r.Count -ne $keys.Count){throw 'Independent original H11 input unavailable.'}
 foreach($n in $keys){if($n -cnotin @($r.Keys)){throw 'Original H11 input schema differs.'}}
 foreach($n in 'SchemaVersion','OpenSeconds','AlignedTick'){
  if($r[$n] -isnot [int] -and $r[$n] -isnot [long]){throw 'Original H11 fixed selection malformed.'}
 }
 if($r.SchemaVersion -ne 1 -or $r.Kind -isnot [string] -or $r.Kind -cne 'SupervisedH11' -or
    $r.ScriptParticipant -isnot [string] -or $r.ScriptParticipant -cne 'A:1' -or
    $r.OpenSeconds -ne 30 -or $r.AlignedTick -ne 1800 -or
    $r.SetupReviewRef -isnot [string] -or [string]::IsNullOrWhiteSpace($r.SetupReviewRef) -or $r.SetupReviewRef.Length -gt 256){
  throw 'Original fixed H11 selection differs.'
 }
 foreach($n in 'ScenarioSha256','SourceSha256','HookSha256'){
  if($r[$n] -isnot [string] -or $r[$n] -cnotmatch '\A[0-9A-F]{64}\z' -or $r[$n] -cne $Pins[$n]){throw 'Original H11 reviewed input correspondence differs.'}
 }
 if($r.ScenarioSha256 -cne '71925F8791A25B3FFA221246EC30FD965DDEBFB7650C060CAA31BABE9C72CCC7'){
  throw 'H11 requires the original stock scenario input.'
 }
 # This binds the already independently reviewed record, not a review manufactured here.
 @{}+$r
}
function Initialize-LiveH11OriginalSetup($Context,$Pins,$ReviewedInput) {
 if($Context.mode -cne 'H11' -or $Context.children.Count -ne 0 -or $Context.H11StartupData -or
    $Context.FullDisplayStartupData -or $Context.ContactDenialStartupData -or
    $Context.runId -isnot [string] -or $Context.runId -cnotmatch '\A[A-Za-z0-9_-]{1,128}\z' -or
    $Context.identity -isnot [long] -or $Context.identity -le 0 -or $Context.processSeed -isnot [long] -or
    $Context.processSeed -le 0 -or $Context.processSeed -gt ([long]::MaxValue-2)){
  throw 'Dedicated original H11 setup unavailable.'
 }
 $original=Resolve-LiveH11ReviewedInput $Pins
 if($ReviewedInput -isnot [Collections.IDictionary] -or $ReviewedInput.Count -ne $original.Count){
  throw 'Original H11 reviewed input changed before setup.'
 }
 foreach($n in $original.Keys){
  if($n -cnotin @($ReviewedInput.Keys) -or $ReviewedInput[$n].GetType() -ne $original[$n].GetType() -or $ReviewedInput[$n] -cne $original[$n]){
   throw 'Original H11 reviewed input changed before setup.'
  }
 }
 # Capture values are this owner's original prospective allocations; never independently observed facts.
 $selection=@{SchemaVersion=1;Kind='SupervisedH11';RunLabel=$Context.runId;Run=$Context.identity;Session=$Context.identity;
   HostProcess=($Context.processSeed+1L);ClientAProcess=($Context.processSeed+2L);
   ScenarioSha256=$original.ScenarioSha256;SourceSha256=$original.SourceSha256;HookSha256=$original.HookSha256;
   SetupReviewRef=$original.SetupReviewRef;OpenSeconds=30;AlignedTick=1800}
 $Context.H11StartupData=@{Selection=$selection;Snapshot=[Management.Automation.PSSerializer]::Serialize($selection,6);
   ReviewedInput=$original;Owner=$Context;ClaimsOnly=$true;LifetimeReview=$null;SharedScopeReview=$null}
}
function Set-LiveH11ChildSelection($Environment,$Context,[string]$Role,[int]$Attempt,[long]$AssignedCaptureIdentity) {
 $field='WRECKSHOP_H11_SELECTION';[void]$Environment.Remove($field)
 if(!$Context.H11StartupData){return}
 $d=$Context.H11StartupData;$s=$d.Selection
 if($Context.mode -cne 'H11' -or ![object]::ReferenceEquals($d.Owner,$Context) -or
    [Management.Automation.PSSerializer]::Serialize($s,6) -cne $d.Snapshot -or
    $Role -cnotin @('Host','A') -or $Attempt -ne 1 -or
    $Context.FullDisplayStartupData -or $Context.ContactDenialStartupData){throw 'Original H11 child setup changed.'}
 $expected=if($Role -ceq 'Host'){$s.HostProcess}else{$s.ClientAProcess}
 if($AssignedCaptureIdentity -ne $expected -or $Environment['WRECKSHOP_LIVE_RUN_ID'] -cne [string]$s.Run -or
    $Environment['WRECKSHOP_LIVE_SESSION_ID'] -cne [string]$s.Session -or
    $Environment['WRECKSHOP_LIVE_PROCESS_ID'] -cne [string]$expected){throw 'Actual original H11 capture allocation differs.'}
 # Data is supplied only to the actual original child. It does not certify the actual baseline or pause.
 $Environment[$field]=(@{schema=1;kind='SupervisedH11';run_label=$s.RunLabel;run=$s.Run;session=$s.Session;
   host=$s.HostProcess;capture=$expected;role=$Role;attempt=1;open_seconds=30;aligned_tick=1800}|ConvertTo-Json -Compress)
}