# Ordinary Full source only. All storage bodies below remain UNEXECUTED in this job.
function Resolve-LiveOrdinaryFullExplicitSelection {
 param([string]$Mode,[string]$ReviewedScenarioSha256,[string]$Scalar,[Collections.IDictionary]$Typed)
 if(!$Scalar){return $Typed}
 if($Mode -cne 'Full' -or $Scalar -cnotmatch '\A[0-9A-F]{64}\z' -or $Scalar -ceq ('0'*64) -or $Scalar -cne $ReviewedScenarioSha256){throw 'Explicit ordinary Full scalar differs from original reviewed scenario'}
 $one=@{SchemaVersion=1;Kind='SupervisedOrdinaryFull';ScenarioSha256=$Scalar}
 if($Typed){if(($Typed.SchemaVersion -isnot [int] -and $Typed.SchemaVersion -isnot [long]) -or $Typed.Count -ne 3 -or $Typed.SchemaVersion -ne 1 -or $Typed.Kind -cne $one.Kind -or $Typed.ScenarioSha256 -cne $Scalar){throw 'Contradictory ordinary Full opt-in inputs'}}
 $one
}
function Read-LiveOwnedFullJson([byte[]]$Bytes) {
 $text=[Text.UTF8Encoding]::new($false,$true).GetString($Bytes)
 $value=$text|ConvertFrom-Json -AsHashtable -Depth 16
 if($value -isnot [Collections.IDictionary]){throw 'Expected one owned Full object'}
 $value
}
function Test-LiveFullRequestCorrespondence($Expected,$Actual) {
 if($Actual -isnot [Collections.IDictionary] -or $Actual.Count -ne 7 -or ($Actual.schemaVersion -isnot [int] -and $Actual.schemaVersion -isnot [long]) -or ($Actual.anchorLeadTicks -isnot [int] -and $Actual.anchorLeadTicks -isnot [long])){throw 'Original Full authored request shape differs'}
 foreach($k in 'schemaVersion','mode','scenarioSha256','anchorLeadTicks'){if($Expected[$k] -cne $Actual[$k]){throw 'Original Full request scalar differs'}}
 foreach($group in @(@('expected',@('run','session','host','viewer_b','anchor','fences','trigger_ticks')),@('admission',@('sequence','tick','peer','epoch','player')),@('anchorSource',@('sequence','tick')))){
  if($Actual[$group[0]].Count -ne $group[1].Count){throw 'Original Full request group differs'}
  foreach($k in $group[1]){if(($Expected[$group[0]][$k]|ConvertTo-Json -Compress) -cne ($Actual[$group[0]][$k]|ConvertTo-Json -Compress)){throw 'Original Full request field differs'}}
 }
}
function Read-LiveOwnedFullClosure($State) {
 if($State.Closed){throw 'Full closed reader already consumed'};$State.Closed=$true
 try {
  $ctx=$State.Context;$sel=$State.Selection
  $hosts=@($ctx.children|ForEach-Object{$_.record}|Where-Object{$_.role -ceq 'Host'})
  if(!$State.Submitted -or $ctx.active.Contains('Host') -or $hosts.Count -ne 1 -or $hosts[0].attempt -ne 1 -or $hosts[0].identity -ne $sel.HostProcess -or $hosts[0].exit -ne 0 -or $hosts[0].authority -cne 'host.trace.jsonl.authority.jsonl'){throw 'Full requires original clean closed Host after its IO owner release'}
  $requestBytes=$State.Scope.ReadRequest();if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($requestBytes)) -cne $State.RequestSha256){throw 'Original immutable Full request changed'}
  $native=Read-LiveOwnedFullJson ($State.Scope.ReadResult())
  $journalBytes=$State.Scope.ReadClosedJournal();if($journalBytes[-1] -ne 10){throw 'Original Host recorder is not drained'}
  $text=[Text.UTF8Encoding]::new($false,$true).GetString($journalBytes);$lines=$text.Split([char]10);$parsed=[Collections.Generic.List[object]]::new()
  for($i=0;$i -lt $lines.Length-1;$i++){if($lines[$i].Length -gt 65536){throw 'Original authority line exceeds existing bound'};$parsed.Add((Read-LiveOwnedFullJson ([Text.Encoding]::UTF8.GetBytes($lines[$i]))))}
  if($parsed.Count -lt 3){throw 'Original authority recorder unavailable'}
  $header=$parsed[0];$footer=$parsed[$parsed.Count-1];$rows=@($parsed.GetRange(1,$parsed.Count-2))
  if($header.kind -cne 'authorityCapture' -or $header.schemaVersion -ne 1 -or $header.runId -ne $sel.Run -or $header.sessionId -ne $sel.Session -or $header.process -ne $sel.HostProcess -or $footer.kind -cne 'end' -or $footer.complete -isnot [bool] -or !$footer.complete -or $footer.stopComplete -isnot [bool] -or !$footer.stopComplete -or $footer.incompleteTicks -ne 0 -or $footer.workerTelemetryDrops -ne 0){throw 'Original complete Full recorder identity/footer differs'}
  Assert-ObservationSequence $rows $footer.attempted $footer.written $footer.droppedRecords
  $settings=@($rows|Where-Object{$_.kind -ceq 'viewerDisplaySettings'})
  if($settings.Count -ne 1){throw 'Missing or duplicate actual native Full settings row'}
  $mapped=Confirm-Db100FullDisplayNativeEvent $State.Request $State.RequestSha256 $header $settings[0] $native
  $journal=@{Header=$header;Rows=$rows;Footer=$footer}
  @{AuthorityHeader=$header;Event=$mapped.Confirmed.Event;Journal=$journal;Footer=$footer}
 } finally {& $State.Release}
}
function Submit-LiveOwnedFullRequest($State,$Selection,$AuthoredRequest) {
 if($State.Submitted -or $State.Closed){throw 'Original Full submission already consumed'};$State.Submitted=$true
 try {
  foreach($k in 'Mode','ScenarioSha256','Run','Session','HostProcess'){if($Selection[$k] -cne $State.Selection[$k]){throw 'Original authenticated Full selection differs'}}
  $ctx=$State.Context
  if($ctx.mode -cne 'Full' -or !$ctx.active.Contains('Host') -or $ctx.active.Host.record.attempt -ne 1 -or $ctx.active.Host.record.identity -ne $State.Selection.HostProcess -or !$ctx.FullDisplayBinding){throw 'Original Full Host/B binding unavailable'}
  $expected=New-LiveFullDisplayApplicationRequest $ctx.FullDisplayBinding $State.Pins.ScenarioSha256
  Test-LiveFullRequestCorrespondence $expected $AuthoredRequest
  $data=Convert-Db99FullDisplayApplicationRequest $AuthoredRequest $State.Pins.ScenarioSha256
  $written=$State.Scope.PublishRequest([byte[]]$data.Bytes)
  if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($written)) -cne $data.Sha256){throw 'Published Full request differs from original bytes'}
  $State.RequestSha256=$data.Sha256
  $State.Request=($AuthoredRequest|ConvertTo-Json -Depth 12 -Compress)|ConvertFrom-Json -AsHashtable -Depth 16
  $readCommand=Get-Command -Name Read-LiveOwnedFullClosure -CommandType Function -ErrorAction Stop
  $reader={& $readCommand $State}.GetNewClosure()
  @{RequestSha256=$State.RequestSha256;ReadClosed=$reader}
 } catch {& $State.Release;throw}
}
function New-LiveOrdinaryFullDisplayOwner {
 param([Collections.IDictionary]$Context,[Collections.IDictionary]$Pins)
 if($Context.mode -cne 'Full' -or !$Context.FullDisplayStartupData -or ($Context.Contains('FullFixtureDataState') -and $Context.FullFixtureDataState)){throw 'One explicit ordinary Full startup data owner required'}
 $selection=$Context.FullDisplayStartupData.Selection
 if($selection.Mode -cne 'Full' -or $selection.ScenarioSha256 -cne $Pins.ScenarioSha256 -or $selection.Run -ne $Context.identity -or $selection.Session -ne $Context.identity){throw 'Original Full setup is not independently bound'}
 $root=[IO.Path]::GetFullPath($Context.paths.testing)
 if((Split-Path -Leaf $root) -cne $Context.runId -or [IO.Path]::GetFullPath($Context.hookContext.workingDirectory) -ine (Join-Path $root 'stage/movement')){throw 'Original owned Full stage differs'}
 # Compile this fixed private component only for the explicit owner, never at B.
 if(!('WreckshopOrdinaryFull.DataScope' -as [type])){Add-Type -Path "$PSScriptRoot/private/full-data-scope.cs"}
 $scope=[WreckshopOrdinaryFull.DataScope]::Bind($root,$Context.runId)
 $privateSelection=@{};foreach($k in 'Mode','ScenarioSha256','Run','Session','HostProcess'){$privateSelection[$k]=$selection[$k]}
 $state=@{Context=$Context;Pins=@{ScenarioSha256=[string]$Pins.ScenarioSha256};Selection=$privateSelection;Scope=$scope;Submitted=$false;Closed=$false;Released=$false;Request=$null;RequestSha256=$null}
 $release={if(!$state.Released){$state.Released=$true;$state.Scope.Dispose()}}.GetNewClosure();$state.Release=$release
 $Context.FullFixtureDataState=$state;$Context.FullFixtureDataRelease=$release
 $submitCommand=Get-Command -Name Submit-LiveOwnedFullRequest -CommandType Function -ErrorAction Stop
 $submit={param($Selection,$AuthoredRequest) & $submitCommand $state $Selection $AuthoredRequest}.GetNewClosure()
 @{Selection=$selection;Submit=$submit}
}



