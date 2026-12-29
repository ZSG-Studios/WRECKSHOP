$gameplayFixtures = [IO.Path]::GetFullPath("$PSScriptRoot/../../multiplayer")
# Exercise the public gameplay readers without starting any roles.
. "$gameplayFixtures/../../live/session/evidence.ps1"
. "$gameplayFixtures/../../live/session/observations.ps1"
. "$gameplayFixtures/../../live/session/early-movement.ps1"
. "$gameplayFixtures/../../live/session/lane-limit.ps1"
. "$gameplayFixtures/../../live/scenarios/lane-limit.ps1"

function New-MovementObservationFixture($Directory) {
    $a = @{role='A'; identity=102; attempt=1; log='early-a.log'; baselineEpoch=11}
    $b = @{role='B'; identity=103; attempt=1; log='early-b.log'; baselineEpoch=21}
    $ctx = @{mode='EarlyMovement'; identity=77; paths=@{logs=$Directory}; children=@(@{record=$a},@{record=$b})
        phases=[Collections.Generic.List[object]]::new()}
    $record = @{identity=101; authority='early-host.jsonl'}
    $plan = @{Expected=@{}; Signals=@{}}
    $journal = [Collections.Generic.List[object]]::new()
    $journal.Add(@{kind='authorityCapture'; schemaVersion=1; runId=77; sessionId=77; process=101})
    $journal.Add(@{kind='admittedPeer'; sequence=1; epoch=11; peer=401; player=301})
    $line = 0
    foreach ($row in @(
        'a-baseline 20 -100 0 0', 'a-entry 84 10 1 12', 'a-held-inside 144 10 1 12',
        'a-exit 184 100 1 21', 'b-first-join 300 100 1 21'
    )) {
        $id,$tick,$x,$hits,$rev = $row.Split(' ')
        $client = $a
        if ($id -eq 'b-first-join') {
            $line = 0
            $client = $b
            $journal.Add(@{kind='admittedPeer'; sequence=$journal.Count; epoch=21; peer=402; player=302})
        }
        $owner = if ($id -ne 'a-baseline') { 301 }
        $label = if ($owner) { 'Some(301)' } else { 'None' }
        $baseline = if ($line) { 'false' } else { 'true' }
        $line++
        $ctx.phases.Add(@{signal=$id; role=$client.role; process=$client.identity; attempt=1
            log=$client.log; line=$line; tick=[long]$tick; epoch=$client.baselineEpoch})
        $plan.Expected[$id] = @{Xmm=[int]$x; Hits=[int]$hits}
        $plan.Signals[$id] = @{Tick=[long]$tick}
        "client_observation local_us=$tick epoch=$($client.baselineEpoch) tick=$tick body_id=9 position_mm=[$x, 0, 0] owner=$label revision=$rev contacts=$hits baseline=$baseline" |
            Add-Content -LiteralPath (Join-Path $Directory $client.log)
        $snapshot = @{bodyId=9; positionMm=@([int]$x,0,0); owner=$owner; revision=[int]$rev; contacts=[int]$hits}
        $journal.Add(@{kind='laneCommit'; sequence=$journal.Count; tick=[long]$tick; snapshotStatus='observed'; snapshot=$snapshot})
        if ($id -eq 'a-baseline') {
            $journal.Add(@{kind='laneCommit'; sequence=$journal.Count; tick=60; requestId=9
                snapshotStatus='observed'; beforeXMm=-100; afterXMm=-90})
        }
    }
    $written = $journal.Count - 1
    $journal.Add(@{kind='end'; complete=$true; lastTick=300; attempted=$written; written=$written
        droppedRecords=0; incompleteTicks=0; workerTelemetryDrops=0})
    $journal | ForEach-Object { $_ | ConvertTo-Json -Depth 5 -Compress } |
        Set-Content -LiteralPath (Join-Path $Directory $record.authority)
    @{Context=$ctx; Plan=$plan; Record=$record}
}

function Assert-MovementRefusal($case) {
    $message = try { $null = & $case.read } catch { $_.Exception.Message }
    if (!$message -or !$message.Contains($case.reason)) { throw "Fixture failed: $($case.id): $message" }
}
