# Private selected owner retention. No review, source issuance or role control.
function Get-LiveContactOriginalChild($Context,$Role) {
 if(!(Test-LiveInnerSelected $Context) -or $Role -cnotin @('Host','A','B')){throw 'Original selected source unavailable.'}
 $xs=@($Context.children|Where-Object {$_.record.role -ceq $Role -and $_.record.attempt -eq 1})
 if($xs.Count -ne 1 -or !$Context.active.Contains($Role) -or ![object]::ReferenceEquals($Context.active[$Role],$xs[0])){Set-LiveInnerObservationUnknown $Context 'original-active-child-substituted';throw 'Original active child differs.'}
 $child=$xs[0];$binding=Get-LiveInnerOriginalBinding $Context $child
 if(!$binding -or $Context.ContactDenialInnerObservation.Unknown){throw 'Original child/stream/pump association unavailable.'}
 foreach($task in @($binding.References[5],$binding.References[6])){if($task.IsCanceled -or $task.IsFaulted){Set-LiveInnerObservationUnknown $Context 'original-copy-task-failed';throw 'Original capture task failed.'}} 
 $child
}
function Read-LiveContactOriginalPrefix($Context,$Role) {
 $child=Get-LiveContactOriginalChild $Context $Role
 $leaf=if($Role -ceq 'Host'){$child.record.authority}else{$child.record.trace}
 if($leaf -isnot [string] -or $leaf -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9.-]{0,127}\z'){throw 'Original capture assignment unavailable.'}
 if(!$Context.Contains('ContactOriginalRetained')){$Context.ContactOriginalRetained=@{}}
 $states=$Context.ContactOriginalRetained;$state=$states[$Role]
 if(!$state){
  # Open only the capture leaf assigned at this original child's native creation.
  $path=Join-Path $Context.paths.logs $leaf
  try {$item=Get-Item -LiteralPath $path -Force -ErrorAction Stop}catch [Management.Automation.ItemNotFoundException]{return}
  if($item.PSIsContainer -or $item.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)){throw 'Original capture is not an ordinary record.'}
  $stream=[IO.FileStream]::new($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite,1,[IO.FileOptions]::None)
  $state=@{Context=$Context;Child=$child;Record=$child.record;Owner=Get-LiveInnerOriginalBinding $Context $child;
   Stream=$stream;OriginalStream=$stream;Leaf=$leaf;Path=$path;Bytes=[byte[]]@();Lines=@();CaptureRef=[guid]::NewGuid().ToString('N');Occurrences=@{};Unavailable=$false}
  $states[$Role]=$state
  # Existing finally disposes every child cursor; no separate IO lifetime or task.
  $child.cursors+=@{reader=$stream}
 }
 try {
  if($state.Unavailable -or ![object]::ReferenceEquals($state.Stream,$state.OriginalStream) -or ![object]::ReferenceEquals($state.Context,$Context) -or
   ![object]::ReferenceEquals($state.Child,$child) -or ![object]::ReferenceEquals($state.Record,$child.record) -or
   ![object]::ReferenceEquals($state.Owner,(Get-LiveInnerOriginalBinding $Context $child)) -or $state.Leaf -cne $leaf){throw 'Retained original source was substituted.'}
  $stream=$state.Stream;$length=$stream.Length
  if($length -gt 8388608 -or $length -lt $state.Bytes.Length){throw 'Original capture bound or append continuity differs.'}
  $stream.Position=0;$bytes=[byte[]]::new([int]$length);$n=0
  while($n -lt $bytes.Length){$got=$stream.Read($bytes,$n,$bytes.Length-$n);if(!$got){throw 'Original capture changed during read.'};$n+=$got}
  for($i=0;$i -lt $state.Bytes.Length;$i++){if($bytes[$i] -ne $state.Bytes[$i]){throw 'Original retained bytes changed.'}}
  $end=[array]::LastIndexOf($bytes,[byte]10);if($end -lt 0){$state.Bytes=$bytes;return}
  $utf8=[Text.UTF8Encoding]::new($false,$true);$start=0;$lines=[Collections.Generic.List[object]]::new()
  for($i=0;$i -le $end;$i++){if($bytes[$i] -ne 10){continue}
   $text=$utf8.GetString($bytes,$start,$i-$start).TrimEnd([char]13)
   if($start -eq 0){$text=$text.TrimStart([char]0xfeff)}
   if(!$text -or ($i-$start) -gt 65536){throw 'Original complete capture row is absent or oversized.'}
   $row=ConvertFrom-LiveReplacementJson $text
   $lines.Add(@{Text=$text;Row=$row;Offset=[long]$start;Length=[long]($i-$start+1)})
   $start=$i+1
  }
  $h=$lines[0].Row;$s=$Context.ContactDenialStartupData.Selection
  $kind=if($Role -ceq 'Host'){'authorityCapture'}else{'capture'}
  if($h.kind -isnot [string] -or $h.kind -cne $kind -or !(Test-LiveTrialAnchorInteger $h.schemaVersion) -or $h.schemaVersion -ne 1 -or $h.runId -ne $s.Run -or
     $h.sessionId -ne $s.Session -or $h.process -ne $child.record.identity -or
     ($Role -cne 'Host' -and $h.role -cne 'client')){throw 'Actual original capture header differs.'}
  foreach($field in 'runId','sessionId','process'){if(!(Test-LiveTrialAnchorInteger $h[$field])){throw 'Original header identity type differs.'}}
  $events=@(for($i=1;$i -lt $lines.Count;$i++){
   $r=$lines[$i].Row
   if(!(Test-LiveTrialAnchorInteger $r.sequence) -or $r.sequence -ne $i -or $r.kind -cin @('gap','end','capture','authorityCapture')){throw 'Original prefix sequence is interrupted.'}
   if(!$state.Occurrences.Contains($i)){$state.Occurrences[$i]=[guid]::NewGuid().ToString('N')}
   # The opaque ref indexes this retained raw source occurrence; its syntax is no proof.
   @{Row=(Convert-ContactDenialConnectedNumbers $r);SourceRef=$state.Occurrences[$i];CaptureRef=$state.CaptureRef;
     SourceByteOffset=$lines[$i].Offset;SourceByteLength=$lines[$i].Length}
  })
  $state.Bytes=$bytes;$state.Lines=$lines.ToArray()
  @{Path=$state.Path;Header=$h;CaptureRef=$state.CaptureRef;Events=$events}
 } catch {$state.Unavailable=$true;throw}
}
function Get-LiveContactOriginalHostPrefix($Context) {
 $p=Read-LiveContactOriginalPrefix $Context Host;if(!$p){return}
 $originalHost=Get-LiveContactOriginalChild $Context Host
 $workers=@($Context.workers|Where-Object {$_.record.hostPid -eq $originalHost.record.pid})
 if($workers.Count -ne 1 -or !(Test-LiveTrialAnchorInteger $workers[0].record.identity)){return}
 $s=$Context.ContactDenialStartupData.Selection
 $lane=Read-LiveTrialHostAnchor $p.Path $s.Run $s.Session $s.HostProcess $workers[0].record.identity
 if(!$lane){return}
 $raw=@($p.Events|Where-Object {$_.Row.sequence -eq $lane.SourceSequence -and $_.Row.kind -ceq 'laneCommit'})
 if($raw.Count -ne 1 -or $raw[0].SourceByteOffset -ne $lane.SourceByteOffset -or
    $raw[0].SourceByteLength -ne $lane.SourceByteLength -or $raw[0].Row.tick -ne $lane.Tick){return}
 $p.LaneCommit=$lane
 $slots=@($p.Events|Where-Object {$_.Row.kind -ceq 'gamePlayerSlot'})
 $p.Slots=$slots;$p.SlotRef=if($slots.Count -eq 1){$slots[0].SourceRef}else{$null}
 $p
}
function Get-LiveContactOriginalAObservation($Context) {
 $originalHost=Get-LiveContactOriginalHostPrefix $Context;$client=Read-LiveContactOriginalPrefix $Context A
 if(!$originalHost -or !$client){return}
 $peers=@($client.Events|Where-Object {$_.Row.kind -cin @('gamePeerConnected','gamePeerAmbiguous')})
 $loads=@($client.Events|Where-Object {$_.Row.kind -ceq 'gameScriptLoaded'})
 if(@($peers|Where-Object {$_.Row.kind -ceq 'gamePeerAmbiguous'}).Count -or $peers.Count -gt 1 -or $loads.Count -gt 1 -or $originalHost.Slots.Count -gt 1){throw 'Original A source is ambiguous.'}
 $firstOffer=$Context.ContactDenialObservedRoute.Binding.Scenario.Plan.FirstOfferTick
 if($originalHost.LaneCommit.Tick -ge $firstOffer){throw 'Original A association missed the original first-offer fence.'}
 if($peers.Count -ne 1 -or $loads.Count -ne 1 -or $originalHost.Slots.Count -ne 1){return}
 $client.ConnectedRef=$peers[0].SourceRef
 $a=Get-LiveContactOriginalChild $Context A;$s=$Context.ContactDenialStartupData.Selection
 $allocation=@{RunId=$s.RunId;Participant='A:1';Attempt=1;Run=$s.Run;Session=$s.Session;HostProcess=$s.HostProcess;Process=$a.record.identity}
 @{Host=$originalHost;Client=$client;Allocation=$allocation;ScriptObservationRef=$loads[0].SourceRef}
}
function Get-LiveContactOriginalRetainedPublic($Context) {
 $result=@()
 if(!$Context.ContactOriginalRetained){return ,$result}
 foreach($role in @('Host','A','B')){
  $s=$Context.ContactOriginalRetained[$role];if(!$s){continue}
  $keep=@('gamePlayerSlot','gamePeerConnected','gamePeerAmbiguous','gameScriptLoaded')
  $anchor=$Context.ContactDenialRetainedHostAnchor.LaneCommit.SourceSequence
  $rows=@(for($i=1;$i -lt $s.Lines.Count;$i++){
   $line=$s.Lines[$i];if($line.Row.kind -cnotin $keep -and !($role -ceq 'Host' -and $line.Row.sequence -eq $anchor)){continue}
   $raw=[byte[]]::new([int]$line.Length);[Array]::Copy($s.Bytes,[int]$line.Offset,$raw,0,$raw.Length)
   @{SourceRef=$s.Occurrences[$i];CaptureRef=$s.CaptureRef;Sequence=$line.Row.sequence;
     ByteOffset=$line.Offset;ByteLength=$line.Length;Sha256=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($raw))}
  })
  $result+=@{Role=$role;Process=$s.Record.identity;Leaf=$s.Leaf;CaptureRef=$s.CaptureRef;
    State=if($s.Unavailable -or $Context.ContactDenialInnerObservation.Unknown){'Unavailable'}else{'UnreviewedOriginalObservedPrefix'};Occurrences=$rows;LifetimeReview=$null;SharedScopeReview=$null}
 }
 return ,$result
}
