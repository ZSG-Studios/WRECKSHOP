. "$tools/live/gameplay/readers.ps1"
$baselineBundle = @{SegmentAnchorTick=900; OriginalLogs=@{}; AuthorityCapture=@()}
$baselineContext = @{mode='GameplayImpaired'; identity=7; active=@{}; paths=@{logs=$scratch}; children=@(); phases=@()}
foreach ($role in 'A','B') {
    $suffix = $role.ToLowerInvariant()
    $process = if ($role -ceq 'A') { 9 } else { 10 }
    $tick = if ($role -ceq 'A') { 100 } else { 105 }
    $owner = if ($role -ceq 'B') { 31 }
    $ownerText = if ($owner) { "Some($owner)" } else { 'None' }
    $record = @{role=$role;attempt=1;identity=$process;log="client-$suffix.log";trace="client-$suffix.trace.jsonl";baselineEpoch=$process;stop='Clean'}
    $phase = @{role=$role;attempt=1;process=$process;log=$record.log;line=2;tick=$tick;epoch=$process;signal="supplemental-$suffix-baseline"}
    $header = @{kind='capture';schemaVersion=1;role='client';runId=7;sessionId=7;process=$process}
    $stdout = @(
        'before'
        "client_observation local_us=1 epoch=$process tick=$tick body_id=22 position_mm=[-100, 0, 0] owner=$ownerText revision=0 contacts=0 baseline=true"
        "client_view phase=movement local_us=2 epoch=$process tick=$tick body_id=22"
    )
    $baselineContext.children += @{record=$record}
    $player = if ($role -ceq 'A') { 31 } else { 32 }
    $baselineBundle.OriginalLogs[$role] = $record.log
    $baselineBundle["Client$role"] = @{Run=7;Session=7;Process=$process;Player=$player;Peer=$player+10;Epoch=$process;Lines=$stdout}
    $baselineBundle.AuthorityCapture += @(
        @{kind='admittedPeer';epoch=$process;player=$player;peer=$player+10;tick=$tick-1;sequence=2*$process}
        @{kind='publishState';epoch=$process;peer=$player+10;tick=$tick;sequence=2*$process+1
            state=@{bodyId=22;owner=$owner;revision=0;contacts=0;positionMm=@(-100,0,0)}}
    )
    $baselineContext.phases += $phase
    [IO.File]::WriteAllLines((Join-Path $scratch $record.log),[string[]]$stdout)
    [IO.File]::WriteAllLines((Join-Path $scratch $record.trace),[string[]]@(($header | ConvertTo-Json -Compress)))
}
$phaseB = $baselineContext.phases[1]
$recordB = $baselineContext.children[1].record
