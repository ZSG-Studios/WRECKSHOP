# Definitions only. No activation and no review result. Explicit selected owner only.
function Initialize-LiveContactDenialProspectiveScope($Context,$Original) {
 if (!$IsWindows -or $Context.mode -cne 'ContactDenial' -or $Context.children.Count -ne 0 -or
     $Context.Contains('ContactProspectiveScopeSource') -or $Original -isnot [Collections.IDictionary] -or $Original.Count -ne 10) {
  throw 'Original prospective setup unavailable.'
 }
 foreach($n in 'StartupRef','OwnerReleaseRef','SlotReviewRef'){
  if($Original[$n] -isnot [string] -or [string]::IsNullOrWhiteSpace($Original[$n])){throw 'Reviewed original setup reference unavailable.'}
 }
 # Prior arbitrary labels and post-close review outputs are not scope observations.
 if($Original.QpcDomainRef){throw 'Prospective scope must be observed by the original local owner.'}
 if($Original.RunId -cne $Context.runId -or $Original.Run -isnot [long] -or $Original.Session -isnot [long] -or
    $Original.Run -ne $Context.identity -or $Original.Session -ne $Context.identity -or
    $Original.HostProcess -isnot [long] -or $Original.HostProcess -ne ($Context.processSeed+1L) -or
    $Original.PlayerA -isnot [long] -or $Original.PlayerB -isnot [long] -or
    $Original.PlayerA -le 0 -or $Original.PlayerB -le 0 -or $Original.PlayerA -eq $Original.PlayerB){throw 'Original prospective run or authored players differ.'}
 $self=$null
 try {
  $self=[Diagnostics.Process]::GetCurrentProcess();$native=$self.SafeHandle
  if(!$native -or $native.IsClosed -or $native.IsInvalid -or $self.HasExited){throw 'Original native prospective source unavailable.'}
  $ref='contact-prospective:'+ [guid]::NewGuid().ToString('N')
  $raw=@{SourceRef=$ref;Context=$Context;Supervisor=$self;NativeSelf=$native;RunId=$Context.runId;Run=$Context.identity;Session=$Context.identity;
         ClockObject=$Context.clock;ObservedQpc=[Diagnostics.Stopwatch]::GetTimestamp();Frequency=[Diagnostics.Stopwatch]::Frequency;
         IssuedCorrelation=$null;LifetimeReview=$null;SharedScopeReview=$null;Closed=$false}
  $Context.ContactProspectiveScopeSource=$raw
  $snapshot=@{}+$Original;$snapshot.QpcDomainRef=$ref
  $raw.OriginalSnapshot=@{}+$snapshot
  return $snapshot
 } catch {if($self){try{$self.Dispose()}catch{}};throw}
}
function Bind-LiveContactDenialProspectiveCorrelation($Context) {
 $raw=$Context.ContactProspectiveScopeSource;$data=$Context.ContactDenialStartupData
 if(!$raw -or !$data -or $raw.IssuedCorrelation -or ![object]::ReferenceEquals($raw.Context,$Context) -or
    ![object]::ReferenceEquals($raw.ClockObject,$Context.clock) -or $data.Selection.QpcDomainRef -cne $raw.SourceRef -or
    $data.ScopeToken -isnot [uint64] -or !$data.ScopeToken){throw 'Original prospective correlation unavailable.'}
 $raw.IssuedCorrelation=$data.ScopeToken
 # This is an observed correlation assignment, never a lifetime or Windows review.
}

function Close-LiveContactDenialProspectiveSource($Context) {
 $raw=$Context.ContactProspectiveScopeSource
 if(!$raw -or $raw.Closed){return}
 $raw.Closed=$true
 # Closes only this observer's handle/reference, never the native supervisor process.
 try{$raw.Supervisor.Dispose()}catch{$raw.ResourceDisposition='unavailable';return}
 $raw.ResourceDisposition='released'
}
