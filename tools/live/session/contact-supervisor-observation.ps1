. "$PSScriptRoot/contact-lifetime.ps1"
. "$PSScriptRoot/contact-closure.ps1"
# IGNORED SOURCE PROPOSAL ONLY. No import/activation in the live session.
# PF65 is the independent reference-continuity consumer, not an evidence source.
function Start-LiveContactSupervisorObservation($Context) {
 if (!(Test-LiveInnerSelected $Context)) { return }
 $self=$null
 try {
  if (!$IsWindows -or $Context.Contains('ContactSupervisorOriginal')) { throw 'Selected original self unavailable' }
  $prospective=$Context.ContactProspectiveScopeSource
  if(!$prospective -or ![object]::ReferenceEquals($prospective.Context,$Context) -or
     ![object]::ReferenceEquals($prospective.ClockObject,$Context.clock) -or
     $prospective.SourceRef -cne $Context.ContactDenialStartupData.Selection.QpcDomainRef -or
     $prospective.IssuedCorrelation -ne $Context.ContactDenialStartupData.ScopeToken){throw 'Original prospective source was not bound.'}
  $self=$prospective.Supervisor
  $native=$prospective.NativeSelf
  if(![object]::ReferenceEquals($native,$self.SafeHandle)){throw 'Original prospective native self changed.'}
  if (!$native -or $native.IsClosed -or $native.IsInvalid -or $self.HasExited) { throw 'Selected native self unavailable' }
  $data=$Context.ContactDenialStartupData
  $state=@{Supervisor=$self;NativeSelf=$native;SessionOwner=$Context;Selection=$data;Ledger=[Collections.Generic.List[object]]::new();Children=@{};ClosureFirst=@{};Revisits=[Collections.Generic.List[object]]::new();ScopeOrigins=[Collections.Generic.List[object]]::new();Unavailable=$false;Closed=$false;ClosedProjection=$null;ScopeSamples=[Collections.Generic.List[object]]::new();Prefix=[guid]::NewGuid().ToString('N');Sequence=0L}
  $Context.ContactSupervisorOriginal=$state
  $opening=New-LiveContactSupervisorBoundary $Context 'Opening' $null
  $opening.Mode='ContactDenial';$opening.LauncherRef=$state.Prefix+':supervisor-original'
  $state.Observer=New-ContactDenialLifetimeObservation $opening
 } catch { $Context.ContactSupervisorObservationFault='original-self-unavailable';if ($self) {try {$self.Dispose()}catch{}} }
}
function New-LiveContactSupervisorBoundary($Context,[string]$Kind,$Child,[bool]$Retain=$true) {
 $s=$Context.ContactSupervisorOriginal
 if (!$s -or $s.Unavailable -or $s.Closed -or
     ![object]::ReferenceEquals($s.SessionOwner,$Context) -or
     ![object]::ReferenceEquals($s.Selection,$Context.ContactDenialStartupData) -or
     ![object]::ReferenceEquals($s.NativeSelf,$s.Supervisor.SafeHandle) -or
     $s.NativeSelf.IsClosed -or $s.NativeSelf.IsInvalid -or $s.Supervisor.HasExited) { throw 'Original self continuity unavailable' }
 if ($s.Sequence -eq [long]::MaxValue) { throw 'Observation sequence unavailable' }
 $s.Sequence++
 $key=$s.Prefix+':'+$s.Sequence
 $e=@{RunId=$Context.runId;Run=[long]$Context.identity;Session=[long]$Context.identity;Supervisor=$s.Supervisor;NativeSelf=$s.NativeSelf;SessionOwner=$Context;SourceRef=$key+':edge';LivenessRef=$key+':live';Kind=$Kind}
 # Independent raw local sampling, NOT SharedScopeReview or authenticated boot proof.
 $token=$Context.ContactDenialStartupData.ScopeToken
 if ($token -isnot [uint64] -or !$token) { throw 'Scope correlation unavailable' }
 $qpc=[Diagnostics.Stopwatch]::GetTimestamp()
 $sample=@{Ref=$key+':scope-sample';NativeSelf=$s.NativeSelf;SessionOwner=$Context;Token=$token;Qpc=$qpc;Frequency=[Diagnostics.Stopwatch]::Frequency;Windows=$IsWindows;Kind=$Kind;Role=if($Child){$Child.record.role}else{'Supervisor'};SourceRef=$key+':scope-sample';SourceEventRef=$key+':edge'}
 if ($Child) {
  $role=$Child.record.role
  if ($Child.record.attempt -ne 1 -or $role -cnotin @('Host','A','B')) { throw 'Original participant unavailable' }
  $e.Role=if($role -ceq 'Host'){'Host'}else{$role+':1'}
  $e.ProcessId=$Child.record.identity
  $e.Process=$Child.process
  if ($Kind -ceq 'Start') {
   if ($s.Children.Contains($role)) { throw 'Original start reused' }
   $handle=$Child.process.SafeHandle
   if (!$handle -or $handle.IsClosed -or $handle.IsInvalid) { throw 'Original child native association unavailable' }
   $s.ScopeOrigins.Add(@{SourceRef=$key+':local-native-start';Supervisor=$s.Supervisor;NativeSelf=$s.NativeSelf;SessionOwner=$Context;Child=$Child;NativeChild=$handle;LocalStartBoundary=$true;Token=$token;ProcessIdentity=$Child.record.identity})
   $s.Children[$role]=@{Child=$Child;Record=$Child.record;Native=$handle;IncarnationRef=$key+':native-child';CaptureRef=$null}
  }
  $original=$s.Children[$role]
  if (!$original -or ![object]::ReferenceEquals($original.Child,$Child) -or ![object]::ReferenceEquals($original.Record,$Child.record)) { throw 'Original child replaced' }
  $e.NativeChild=$original.Native
  $e.IncarnationRef=$original.IncarnationRef
  if ($Kind -cne 'Start') {
   if ($Kind -ceq 'Acquire') { $original.CaptureRef=$key+':capture-original' }
   $e.CaptureRef=$original.CaptureRef
   $e.StdoutSource=$Child.contactDenialSourcePair[0];$e.StderrSource=$Child.contactDenialSourcePair[1]
   $e.StdoutDestination=$Child.streams[0];$e.StderrDestination=$Child.streams[1]
   $e.StdoutPump=$Child.pumps[0];$e.StderrPump=$Child.pumps[1]
  }
 }
 # Original occurrence ledger retains object bindings independently of PF65 projection.
 if ($Retain) {
  $s.Ledger.Add($e)
  $s.ScopeSamples.Add($sample)
 } else {
  # Terminal/drain samples cannot be published until their ORIGINAL edge is accepted.
  if (!$s.PendingScopeSamples) { $s.PendingScopeSamples=@{} }
  $s.PendingScopeSamples[$e.SourceRef]=$sample
 }
 return $e
}
function Add-LiveContactSupervisorObservedEdge($Context,[string]$Kind,$Child,$ActualTerminal=$null,$ActualDrain=$null) {
 if (!(Test-LiveInnerSelected $Context)) { return }
 try {
  $s=$Context.ContactSupervisorOriginal
  if (!$s -or $s.Unavailable -or $Context.ContactSupervisorObservationFault) { throw 'Original interval unavailable' }
  if ($Kind -ceq 'Terminal' -and ($ActualTerminal -isnot [bool] -or !$ActualTerminal -or $Child.record.exit -isnot [int])) { throw 'Original terminal unavailable' }
  if ($Kind -ceq 'Drain' -and ($ActualDrain -isnot [bool] -or !$ActualDrain)) { throw 'Original drain unavailable' }
  $e=New-LiveContactSupervisorBoundary $Context $Kind $Child ($Kind -cnotin @('Terminal','Drain'))
  if ($Kind -cin @('Terminal','Drain')) {
   $e.TerminalObserved=$ActualTerminal
   $e.DrainObserved=$ActualDrain
   if ($Kind -ceq 'Terminal') { $e.ExitCode=$Child.record.exit }
   if (!$s.ClosureFirst.Contains($e.Role)) { $s.ClosureFirst[$e.Role]=@{Terminal=$null;Drain=$null} }
   $first=$s.ClosureFirst[$e.Role]
   $decision=Resolve-ContactDenialClosureEdge $e $first.Terminal $first.Drain
   if ($decision -ceq 'Unavailable') { throw 'Original closure contradictory or incomplete' }
   if ($decision -ceq 'ConsistentRevisit') { [void]$s.PendingScopeSamples.Remove($e.SourceRef);$s.Revisits.Add(@{}+$e);return }
   $first[$Kind]=@{}+$e
   $s.Ledger.Add(@{}+$e)
  }
  Add-ContactDenialLifetimeEdge $s.Observer $e
  if ($s.Observer.Status -ceq 'Unavailable') {
   $s.Unavailable=$true
   if ($s.PendingScopeSamples) { [void]$s.PendingScopeSamples.Remove($e.SourceRef) }
  } elseif ($Kind -cin @('Terminal','Drain')) {
   $sample=$s.PendingScopeSamples[$e.SourceRef]
   if (!$sample -or $sample.SourceEventRef -cne $e.SourceRef) { throw 'Original retained scope sample unavailable' }
   $s.ScopeSamples.Add($sample)
   [void]$s.PendingScopeSamples.Remove($e.SourceRef)
  }
 } catch { if ($Context.ContactSupervisorOriginal) {$Context.ContactSupervisorOriginal.Unavailable=$true};$Context.ContactSupervisorObservationFault='original-boundary-unavailable' }
}
function Close-LiveContactSupervisorObservation($Context) {
 if (!(Test-LiveInnerSelected $Context)) { return $null }
 $s=$Context.ContactSupervisorOriginal
 $projection=$null
 try {
  if (!$s -or $s.Unavailable -or $Context.ContactSupervisorObservationFault) { throw 'Original interval unavailable' }
  $e=New-LiveContactSupervisorBoundary $Context 'Closing' $null
  $e.CaptureRef=$s.Prefix+':closed-interval'
  $projection=Complete-ContactDenialLifetimeObservation $s.Observer $e
  # Completion may REFUSE AS DATA. Only the actual retained successful interval closes this producer.
  if (!$projection -or $projection.Status -isnot [string] -or $projection.Status -cne 'ObservedInterval' -or
      $s.Observer.Status -cne 'Closed') { throw 'Original lifetime interval was not observed' }
  $s.ClosedProjection=$projection
  $s.Closed=$true
 } catch {
  if ($s) { $s.Unavailable=$true; $s.Closed=$false; $s.ClosedProjection=$null }
  if (!$Context.ContactSupervisorObservationFault) { $Context.ContactSupervisorObservationFault='original-closure-unavailable' }
 } finally {
  if ($s -and $s.Supervisor) {
   try { $s.Supervisor.Dispose() }
   catch {
    $s.Unavailable=$true; $s.Closed=$false; $s.ClosedProjection=$null
    if (!$Context.ContactSupervisorObservationFault) { $Context.ContactSupervisorObservationFault='original-closure-unavailable' }
   }
  }
 }
 # Build the public result AFTER cleanup: a finally failure must not escape as an earlier success value.
 if (!$s -or $s.Unavailable -or !$s.Closed -or $Context.ContactSupervisorObservationFault -or
     !$s.ClosedProjection -or $s.ClosedProjection.Status -cne 'ObservedInterval' -or
     ![object]::ReferenceEquals($s.ClosedProjection,$projection) -or $s.Observer.Status -cne 'Closed') {
  return @{LifetimeObservation=$null;LifetimeReview=$null;SharedScopeReview=$null;ScopeState='Unavailable'}
 }
 return @{LifetimeObservation=$s.ClosedProjection;LifetimeReview=$null;SharedScopeReview=$null;
   ScopeState='UnreviewedLocalSamples';ScopeSampleCount=$s.ScopeSamples.Count}
}

function Set-LiveContactSupervisorUnavailable($Context) {
 if (!(Test-LiveInnerSelected $Context)) { return }
 $Context.ContactSupervisorObservationFault='original-owner-failure'
 if ($Context.ContactSupervisorOriginal) { $Context.ContactSupervisorOriginal.Unavailable=$true; $Context.ContactSupervisorOriginal.Closed=$false; $Context.ContactSupervisorOriginal.ClosedProjection=$null }
}

function Get-LiveContactOriginalScopeObservation($Context) {
 if (!(Test-LiveInnerSelected $Context)) { return $null }
 $s=$Context.ContactSupervisorOriginal
 if (!$s -or $s.Unavailable -or !$s.Closed -or $Context.ContactSupervisorObservationFault -or
     !$s.ClosedProjection -or $s.ClosedProjection.Status -isnot [string] -or
     $s.ClosedProjection.Status -cne 'ObservedInterval' -or $s.Observer.Status -cne 'Closed') {
  return @{Status='Unavailable';SharedScopeReview=$null;LifetimeReview=$null}
 }
 # Raw samples name retained private native object associations, never handle values.
 $rows=@(foreach($r in $s.ScopeSamples){@{SourceRef=$r.SourceRef;SourceEventRef=$r.SourceEventRef;Kind=$r.Kind;Role=$r.Role;Token=$r.Token;Qpc=$r.Qpc;Frequency=$r.Frequency;Windows=$r.Windows}})
 $starts=@(foreach($r in $s.ScopeOrigins){@{SourceRef=$r.SourceRef;ProcessIdentity=$r.ProcessIdentity;Token=$r.Token;Origin='OriginalLocalProcessStartReturn'}})
 @{Status='UnreviewedOriginalLocalObservations';RunId=$Context.runId;Run=$Context.identity;Session=$Context.identity;Samples=$rows;OriginalLocalStarts=$starts;IndependentResolutionRef=$null;SharedScopeReview=$null;LifetimeReview=$null}
}


