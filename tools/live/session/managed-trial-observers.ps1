#Requires -Version 7.2
# Two fixed public game-data readers only. No role/process discovery or actions.
function Get-ManagedTrialContext {
    param([Collections.IDictionary]$Context)
    if ($Context.active.Host.process.HasExited -isnot [bool] -or !(Test-LiveTrialAnchorInteger $Context.active.Host.process.Id) -or !(Test-LiveTrialAnchorInteger $Context.active.Host.record.pid)) { throw 'Already-owned Host process observation is missing.' }
    if ($Context.mode -cnotin 'GameplayZero','GameplayImpaired' -or $Context.active.Count -ne 1 -or
        $Context.active.Host.record.role -cne 'Host' -or $Context.active.Host.record.attempt -ne 1 -or
        $Context.active.Host.process.HasExited -or $Context.active.Host.process.Id -ne $Context.active.Host.record.pid) {
        throw 'Managed trial requires the same sole already-owned first Host.'
    }
    $workers=@($Context.workers|Where-Object{$_.process.HasExited -is [bool] -and $_.record.role -ceq 'Worker' -and $_.record.hostPid -eq $Context.active.Host.record.pid -and !$_.process.HasExited -and $_.process.Id -eq $_.record.pid})
    if($workers.Count -ne 1){throw 'Managed trial requires one already-observed owned worker; discovery is not performed here.'}
    $root=[IO.Path]::GetFullPath($Context.paths.testing)
    $run=Split-Path -Leaf $root
    $label=if($Context.mode -ceq 'GameplayZero'){'gameplay-zero'}else{'gameplay-impaired'}
    if($run -cne $Context.runId -or $run -cnotmatch ('\A\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}(?:_\d{2,})?-'+$label+'\z')){throw 'Managed trial run label differs.'}
    $parent=[IO.DirectoryInfo]::new($root)
    foreach($name in 'multiplayer','movement','experiences','testing','.data'){$parent=$parent.Parent;if(!$parent -or $parent.Name -cne $name){throw 'Managed trial workspace is outside the fixed project layout.'}}
    $repo=$parent.Parent.FullName
    $logs=Join-Path $repo ".data/logs/experiences/movement/multiplayer/$run"
    if([IO.Path]::GetFullPath($Context.paths.logs) -ine [IO.Path]::GetFullPath($logs) -or $Context.active.Host.record.authority -cne 'host.trace.jsonl.authority.jsonl'){throw 'Managed trial capture is not the fixed same-run Host output.'}
    foreach($id in @($Context.identity,$Context.active.Host.record.identity,$workers[0].record.identity)){
        if(!(Test-LiveTrialAnchorInteger $id)){throw 'Managed trial logical capture identity is unavailable.'}
    }
    if($workers[0].record.identity -eq $Context.active.Host.record.identity){throw 'Managed trial Host and worker cannot share a logical identity.'}
    Assert-ManagedTrialOrdinary $root -Directory
    Assert-ManagedTrialOrdinary $logs -Directory
    @{Root=$root;RepositoryRoot=$repo;Logs=$logs;Worker=$workers[0];Host=$Context.active.Host.record}
}
function Assert-ManagedTrialOrdinary {
    param([string]$Path,[switch]$Directory,[switch]$AllowArtifactAlias)
    $full=[IO.Path]::GetFullPath($Path)
    if(!$full -or $full.StartsWith('\\',[StringComparison]::Ordinal)){throw 'Managed trial requires a local fixed path.'}
    $parent=if($Directory){$full}else{[IO.Path]::GetDirectoryName($full)}
    while($parent){
        $item=Get-Item -LiteralPath $parent -Force -ErrorAction Stop
        if(!$item.PSIsContainer -or $item.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint) -or $item.LinkType){throw 'Managed trial ancestor is linked or not ordinary.'}
        $next=[IO.Path]::GetDirectoryName($parent);if($next -ceq $parent){break};$parent=$next
    }
    if(!$Directory){$leaf=Get-Item -LiteralPath $full -Force -ErrorAction Stop
        if($leaf.PSIsContainer -or $leaf.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint) -or (!$AllowArtifactAlias -and $leaf.LinkType)){throw 'Managed trial file is linked or not ordinary.'}
    }
}
function Read-ManagedTrialBytes {
    param([IO.Stream]$Stream,[byte[]]$Buffer)
    $offset=0
    while($offset -lt $Buffer.Length){$n=$Stream.Read($Buffer,$offset,$Buffer.Length-$offset);if($n -le 0){throw 'Managed trial bytes ended before the fixed boundary.'};$offset+=$n}
}
function Read-ManagedTrialRecord {
    param([string]$Path)
    Assert-ManagedTrialOrdinary $Path
    $file=[IO.File]::Open($Path,'Open','Read','Read')
    try{if($file.Length -ne 512){throw 'Managed trial record must be exactly 512 bytes.'};$b=[byte[]]::new(512);Read-ManagedTrialBytes $file $b;Assert-ManagedTrialOrdinary $Path;return ,$b}finally{$file.Dispose()}
}
function Get-ManagedTrialNumber {
    param([byte[]]$Bytes,[int]$Offset,[switch]$ZeroAllowed)
    $value=[BitConverter]::ToUInt64($Bytes,$Offset)
    if($value -gt [long]::MaxValue -or (!$ZeroAllowed -and $value -eq 0)){throw 'Managed trial integer is unavailable or outside the original signed planner range.'}
    [long]$value
}
function Read-ManagedTrialSource {
    param([byte[]]$Bytes,[int]$Offset)
    $result=[ordered]@{};$i=0
    foreach($name in 'run','session','host_process','worker_process','tick','source_sequence'){$result[$name]=Get-ManagedTrialNumber $Bytes ($Offset+8*$i);$i++}
    $result
}
function Get-LiveManagedTrialNativeObservation {
    [CmdletBinding()]
    param([Parameter(Mandatory)][Collections.IDictionary]$Context,
          [Parameter(Mandatory)][Collections.IDictionary]$VerifiedStage,
          [string]$ReviewedIncompatibleSha256)
    # Semantic mandatory input; absent pin refuses without prompting or inferring review.
    if($ReviewedIncompatibleSha256 -cnotmatch '\A[0-9A-F]{64}\z'){throw 'Supply the independently reviewed selected incompatible image pin; current-file hashing is not a review.'}
    $owned=Get-ManagedTrialContext $Context
    if([IO.Path]::GetFullPath($VerifiedStage.RunPath) -ine $owned.Root -or $VerifiedStage.ManifestSha256 -cnotmatch '\A[0-9A-F]{64}\z'){throw 'Managed trial stage review is missing or belongs to another run.'}
    $manifest=Join-Path $owned.Root 'stage/stage.json';Assert-ManagedTrialOrdinary $manifest
    if((Get-FileHash -LiteralPath $manifest).Hash -cne $VerifiedStage.ManifestSha256){throw 'Managed trial stage changed.'}
    foreach($role in 'client','server','worker'){
        if($VerifiedStage.ArtifactSha256[$role] -cnotmatch '\A[0-9A-F]{64}\z' -or $VerifiedStage.ArtifactSha256[$role] -cne $Context.artifacts[$role]){throw 'Managed trial reviewed role pins differ.'}
    }
    $mismatch=Join-Path $owned.RepositoryRoot '.data/build/live/gameplay-trial/client/wreckshop-client-incompatible.exe'
    Assert-ManagedTrialOrdinary $mismatch -AllowArtifactAlias
    if((Get-FileHash -LiteralPath $mismatch).Hash -cne $ReviewedIncompatibleSha256){throw 'Reviewed selected incompatible image differs.'}
    $authority=Join-Path $owned.Logs 'host.trace.jsonl.authority.jsonl';Assert-ManagedTrialOrdinary $authority
    $args=@{AuthorityPath=$authority;Run=$Context.identity;Session=$Context.identity;HostProcess=$owned.Host.identity;WorkerProcess=$owned.Worker.record.identity}
    $fact=Read-LiveTrialHostAnchor @args
    if(!$fact){throw 'A genuine same-run canonical native lane row is not yet available at this observation seam.'}
    if($fact.SourceByteLength -gt 8192){throw 'Native lane row exceeds the unchanged managed game envelope.'}
    $stream=[IO.File]::Open($authority,'Open','Read','ReadWrite')
    try{
        if($fact.SourceByteOffset -le 0 -or $fact.SourceByteLength -le 0 -or $fact.SourceByteOffset -gt $stream.Length-$fact.SourceByteLength){throw 'Native lane locator is outside the current same-run capture.'}
        $stream.Position=$fact.SourceByteOffset-1;if($stream.ReadByte() -ne 10){throw 'Native lane locator is not a row boundary.'}
        $row=[byte[]]::new([int]$fact.SourceByteLength);Read-ManagedTrialBytes $stream $row
        if($row[-1] -ne 10 -or [Array]::IndexOf($row,[byte]10) -ne $row.Length-1){throw 'Native lane bytes are not exactly one complete row.'}
    }finally{$stream.Dispose()}
    $parsed=([Text.UTF8Encoding]::new($false,$true).GetString($row).TrimEnd([char]10,[char]13))|ConvertFrom-Json -AsHashtable
    if($parsed.kind -cne 'laneCommit' -or $parsed.snapshotStatus -cne 'observed' -or
       !(Test-LiveTrialAnchorInteger $parsed.snapshot.bodyId) -or $parsed.tick -ne $fact.Tick -or $parsed.sequence -ne $fact.SourceSequence){throw 'Frozen native bytes differ from the actual SV48 observation.'}
    $exact=Read-LiveTrialHostAnchor @args -ExactRow $fact
    foreach($field in 'Run','Session','HostProcess','WorkerProcess','Tick','SourceSequence','SourceByteOffset','SourceByteLength'){if($exact[$field] -ne $fact[$field]){throw 'Native locator changed during observation.'}}
    $null=Get-ManagedTrialContext $Context
    # Numeric fields/digest frozen; bytes are an owned copy consumed by existing admission.
    @{Fact=(New-TrialSelectionReadOnlyRecord $exact);RowBytes=[byte[]]$row.Clone();RowSha256=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($row));IncompatibleSha256=$ReviewedIncompatibleSha256}
}
function Get-LiveManagedTrialHostReceipt {
    [CmdletBinding()]
    param([Parameter(Mandatory)][Collections.IDictionary]$Context,
          [Parameter(Mandatory)][Collections.IDictionary]$Admission)
    $owned=Get-ManagedTrialContext $Context
    if(!$Context.trialHandoff -or ![object]::ReferenceEquals($Context.trialHandoff.Admission,$Admission)){throw 'Managed receipt requires the single original published admission.'}
    if($Context.clock -isnot [Diagnostics.Stopwatch] -or $Context.timeoutSeconds -lt 10 -or $Context.timeoutSeconds -gt 3600){throw 'Original managed job clock/deadline unavailable.'}
    if(!$Admission.IsReadOnly -or !$Admission.AuthoredSelection.IsReadOnly -or !$Admission.VerifiedFact.IsReadOnly){throw 'Managed Host result requires the one frozen original admission.'}
    $expected=[Convert]::FromHexString($Admission.SelectionHex)
    if($expected.Length -ne 512 -or [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($expected)) -cne $Admission.SelectionSha256){throw 'Original managed selection pin differs.'}
    $id=$Admission.AuthoredSelection.scope.identity
    if($id.run -ne $Context.identity -or $id.session -ne $Context.identity -or $id.host_process -ne $owned.Host.identity -or $id.worker_process -ne $owned.Worker.record.identity){throw 'Managed Host result is for a different owner.'}
    $selection=Read-ManagedTrialRecord (Join-Path $owned.Root 'game-selection.bin')
    if([Convert]::ToHexString($selection) -cne $Admission.SelectionHex){throw 'Original managed selection file changed.'}
    $path=Join-Path $owned.Root 'game-acceptance.bin';$pending=Join-Path $owned.Root 'game-acceptance.pending'
    while($true){
        $null=Get-ManagedTrialContext $Context
        if($Context.clock.Elapsed.TotalSeconds -ge $Context.timeoutSeconds){throw 'Original managed job deadline expired before the Host result.'}
        $tick=Get-LiveHostTick $Context
        if($null -ne $tick -and $tick -ge $Admission.AuthoredSelection.proposal.anchor_tick){throw 'Original selected anchor expired before Host acceptance.'}
        if(Test-Path -LiteralPath $path){
            if(Test-Path -LiteralPath $pending){throw 'Managed Host result is incomplete or has conflicting pending state.'}
            try{$actual=Read-ManagedTrialRecord $path;break}catch [IO.IOException]{if(($_.Exception.HResult -band 65535) -ne 32){throw}}
        }
        Start-Sleep -Milliseconds 10
    }
    if([Text.Encoding]::ASCII.GetString($actual,0,8) -cne 'WSGTRES1'){throw 'Managed result has the wrong fixed record kind.'}
    $status=Get-ManagedTrialNumber $actual 440
    if($status -notin 1,2,3){throw 'Managed result is missing or has an unsupported terminal status.'}
    [Array]::Copy([Text.Encoding]::ASCII.GetBytes('WSGTRES1'),0,$expected,0,8);[BitConverter]::GetBytes([ulong]$status).CopyTo($expected,440)
    if([Convert]::ToHexString($actual) -cne [Convert]::ToHexString($expected)){throw 'Actual managed Host bytes differ from the frozen original selection.'}
    $scope=[ordered]@{identity=[ordered]@{run=Get-ManagedTrialNumber $actual 32;session=Get-ManagedTrialNumber $actual 40;host_process=Get-ManagedTrialNumber $actual 48;worker_process=Get-ManagedTrialNumber $actual 56};project_schema=Get-ManagedTrialNumber $actual 16;passive_b=((Get-ManagedTrialNumber $actual 256) -eq 1)}
    $offset=64;foreach($name in 'stage_sha256','host_sha256','client_sha256','incompatible_sha256','worker_sha256','script_a_sha256'){$scope[$name]=[byte[]]$actual[$offset..($offset+31)];$offset+=32}
    $mode=Get-ManagedTrialNumber $actual 24 -ZeroAllowed
    if($mode -notin 0,1 -or $scope.project_schema -ne 3 -or !$scope.passive_b){throw 'Managed result mode/schema/role differs.'}
    $proposal=[ordered]@{mode=if($mode -eq 0){'Zero'}else{'Impaired'};source=(Read-ManagedTrialSource $actual 264);anchor_tick=Get-ManagedTrialNumber $actual 312;segment_tick=Get-ManagedTrialNumber $actual 320;final_tick=Get-ManagedTrialNumber $actual 328}
    $value=switch($status){1{@{kind='Accepted';proposal=$proposal}}2{@{kind='HostRefused'}}3{@{kind='BindingMismatch'}}}
    $receipt=New-TrialSelectionReadOnlyRecord @{schema=(Get-ManagedTrialNumber $actual 8);scope=$scope;value=$value}
    if($status -eq 1){$null=Confirm-LiveTrialLauncherAcceptance -Admission $Admission -ObservedResultBytes $actual -OwnerVerifiedReceipt $receipt}
    $null=Get-ManagedTrialContext $Context
    $receipt
}
