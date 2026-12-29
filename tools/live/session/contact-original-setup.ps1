# Ordinary selected game setup only. No file IO, process or review fabrication.
function Get-LiveContactDenialSetupReview($Pins,$VectorSha256) {
 $r=$Pins.ContactDenialSetupReview
 if($r -isnot [Collections.IDictionary] -or $r.Count -ne 10 -or ($r.SchemaVersion -isnot [int] -and $r.SchemaVersion -isnot [long]) -or $r.SchemaVersion -ne 1 -or
    $r.Kind -cne 'ReviewedOriginalGameSetup' -or $r.VectorSha256 -cne $VectorSha256 -or
    $r.SourceSha256 -cne $Pins.SourceSha256 -or $r.HookSha256 -cne $Pins.HookSha256 -or
    $r.SourceSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or $r.HookSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
    $r.PlayerA -isnot [long] -or $r.PlayerB -isnot [long] -or $r.PlayerA -le 0 -or $r.PlayerB -le 0 -or $r.PlayerA -eq $r.PlayerB){throw 'Independently reviewed original game setup unavailable.'}
 foreach($n in 'StartupRef','OwnerReleaseRef','SlotReviewRef'){if($r[$n] -isnot [string] -or [string]::IsNullOrWhiteSpace($r[$n])){throw 'Original setup review source unavailable.'}}
 # Source/ref equality binds the already independently reviewed pins; it is NOT authentication or a final review.
 @{}+$r
}
function New-LiveContactDenialOriginalSetup($Context) {
 $review=$Context.ContactDenialSetupReview;$raw=$Context.hookContext.ContactDenialPreparedGame
 if($Context.mode -cne 'ContactDenial' -or $Context.children.Count -ne 0 -or $Context.ContainsKey('ContactDenialOriginalSetupSource') -or
    $Context.identity -isnot [long] -or $Context.identity -le 0 -or
    $Context.processSeed -isnot [long] -or $Context.processSeed -le 0 -or $Context.processSeed -eq [long]::MaxValue -or
    !$Context.ContactDenialPreparationReturned -or $raw -isnot [Collections.IDictionary] -or
    $raw.Kind -cne 'PreparedGameRequest' -or $raw.SourceRef -isnot [string] -or !$raw.SourceRef -or
    ![object]::ReferenceEquals($raw.Owner,$Context.hookContext) -or ![object]::ReferenceEquals($raw.Clock,$Context.clock) -or
    $raw.RunId -cne $Context.runId -or $raw.Run -isnot [long] -or $raw.Session -isnot [long] -or $raw.Run -cne $Context.identity -or $raw.Session -cne $Context.identity -or
    $raw.PlayerA -isnot [long] -or $raw.PlayerB -isnot [long] -or
    $review -isnot [Collections.IDictionary] -or $raw.SourceRef -cin @($review.StartupRef,$review.OwnerReleaseRef,$review.SlotReviewRef) -or $review.PlayerA -ne $raw.PlayerA -or $review.PlayerB -ne $raw.PlayerB){throw 'Original successful game preparation fact unavailable.'}
 # These are actual requested player values used by provision, not native assigned slots or admitted clients.
 $Context.ContactDenialOriginalSetupSource=@{Producer=$raw;IndependentReview=$review;LifetimeReview=$null;SharedScopeReview=$null}
 @{RunId=$Context.runId;Run=$Context.identity;Session=$Context.identity;HostProcess=($Context.processSeed+1L);
   PlayerA=$raw.PlayerA;PlayerB=$raw.PlayerB;StartupRef=$review.StartupRef;OwnerReleaseRef=$review.OwnerReleaseRef;
   SlotReviewRef=$review.SlotReviewRef;QpcDomainRef=$null}
}



function Convert-LiveContactDenialLoadedScript($Header,$LoadedOccurrences,$Allocation,$CaptureRef,$ConnectedRef) {
 if($Header -isnot [Collections.IDictionary] -or $Header.kind -cne 'capture' -or $Header.schemaVersion -ne 1 -or $Header.role -cne 'client' -or
    $Allocation.Participant -cne 'A:1' -or $Allocation.Attempt -ne 1 -or
    $CaptureRef -isnot [string] -or !$CaptureRef -or $ConnectedRef -isnot [string] -or !$ConnectedRef -or
    $LoadedOccurrences -isnot [array] -or $LoadedOccurrences.Count -ne 1){throw 'Original A load occurrence unavailable.'}
 $e=$LoadedOccurrences[0];$row=$e.Record
 if($e.CaptureRef -cne $CaptureRef -or $e.ObservationRef -isnot [string] -or !$e.ObservationRef -or
    $e.ObservationRef -ieq $CaptureRef -or $e.ObservationRef -ieq $ConnectedRef -or
    $row -isnot [Collections.IDictionary] -or $row.kind -cne 'gameScriptLoaded' -or
    ($row.sequence -isnot [int] -and $row.sequence -isnot [long]) -or $row.sequence -le 0 -or
    $row.sha256 -isnot [string] -or $row.sha256 -cnotmatch '\A[0-9A-F]{64}\z'){throw 'Original distinct parsed-script source differs.'}
 $values=@{Run=$Header.runId;Session=$Header.sessionId;HostProcess=$row.hostProcess;Process=$Header.process}
 foreach($key in @($values.Keys)){$v=$values[$key];if(($v -isnot [int] -and $v -isnot [long] -and $v -isnot [uint64]) -or
    $v -le 0 -or $v -gt [long]::MaxValue -or $Allocation[$key] -isnot [long] -or $v -ne $Allocation[$key]){throw 'Original loaded script capture is foreign.'};$values[$key]=[long]$v}
 @{Run=$values.Run;Session=$values.Session;HostProcess=$values.HostProcess;Process=$values.Process;
   CaptureRef=$CaptureRef;ObservationRef=$e.ObservationRef;Sha256=$row.sha256}
}
