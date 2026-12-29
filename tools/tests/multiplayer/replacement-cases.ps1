#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../live/session/replacement.ps1"

function New-ReplacementFixture([switch] $InMemory) {
    $directory = 'in-memory'
    if (!$InMemory) {
        $directory = Join-Path (Get-Location).Path ".data/testing/s1-ev6/$([guid]::NewGuid().ToString('N'))"
        $null = New-Item -ItemType Directory -Path $directory
    }
    @{
        Sources=@{
            RunId='test-replace';SessionId=77;LogDirectory=$directory;HostProcess=101;HostAuthority='host.authority.jsonl'
            OriginalProcess=102;OriginalEpoch=19;ReplacementProcess=103;ReplacementAttempt=2
            ReplacementLog='replacement.log';ReplacementTrace='replacement.trace.jsonl'
        }
        Step=@{Kind='ConcurrentReplacement';Role='Host';ByTick=83}
        ClientHeader='{"kind":"capture","schemaVersion":1,"runId":77,"sessionId":77,"process":103,"role":"client"}'
        Log=@(
            'client_observation local_us=10 epoch=21 tick=81 body_id=9 position_mm=[10, 0, 0] owner=Some(40) revision=3 contacts=1 baseline=true'
            'client_render_extraction bevy_frame=42 screen=Movement epoch=Some(21) confirmed_tick=Some(81) owner=Some(40) cue_id=None viewport=Some([800, 600]) camera_m=Some([0.0, 1.0, 2.0]) camera_xyzw=Some([0.0, 0.0, 0.0, 1.0]) visible_body_m=Some([0.01, 0.0, 0.0]) visible_sensor_cue=false'
            'client_frame_readback kind=movement screen=Movement bevy_frame=42 confirmed_tick=Some(81) cue_id=None width=800 height=600 path="fixture/movement.png"'
        )
        Host=@(
            '{"kind":"authorityCapture","schemaVersion":1,"runId":77,"sessionId":77,"process":101}'
            '{"kind":"admittedPeer","sequence":1,"tick":5,"peer":501,"epoch":19,"player":40,"elapsedNs":20,"clockInstance":4,"clockEpoch":5,"nativePoint":{"kind":"event-point","bits":"4010000000000000","clockInstance":4,"clockEpoch":5,"retirementRef":null}}'
            '{"kind":"retiredPeer","sequence":2,"tick":80,"peer":501,"epoch":19,"player":40,"reason":"replacement","elapsedNs":700,"oldExpiryNs":null,"nativeSnapshot":{"kind":"in-force-at-retirement","timerState":"active","deadlineBits":"4024000000000000","clockInstance":4,"clockEpoch":5},"nativePoint":{"kind":"event-point","bits":"4022000000000000","clockInstance":4,"clockEpoch":5}}'
            '{"kind":"admittedPeer","sequence":3,"tick":81,"peer":502,"epoch":21,"player":40,"elapsedNs":750,"clockInstance":4,"clockEpoch":5,"nativePoint":{"kind":"event-point","bits":"4023FFFFFFFFFFFF","clockInstance":4,"clockEpoch":5,"retirementRef":2}}'
        )
    }
}

function Save-ReplacementFixture($Fixture) {
    $base = $Fixture.Sources.LogDirectory
    $Fixture.ClientHeader | Set-Content -LiteralPath (Join-Path $base $Fixture.Sources.ReplacementTrace) -Encoding utf8
    $Fixture.Log | Set-Content -LiteralPath (Join-Path $base $Fixture.Sources.ReplacementLog) -Encoding utf8
    $Fixture.Host | Set-Content -LiteralPath (Join-Path $base $Fixture.Sources.HostAuthority) -Encoding utf8
}

$fixture = New-ReplacementFixture
Save-ReplacementFixture $fixture
$result = @(Read-LiveReplacement -Sources $fixture.Sources -Step $fixture.Step)
if ($result.Count -ne 1 -or $result[0].Presentation.Frame -ne 42 -or $result[0].Presentation.Process -ne 103 -or
    $result[0].Presentation.ReadbackLine -ne 3 -or $result[0].Authority.Player -ne 40 -or
    $result[0].Authority.ActivationTick -ne 81 -or $result[0].Authority.RetiredAtNs -ne 700 -or
    $result[0].Authority.ActivatedAtNs -ne 750 -or $null -ne $result[0].Authority.OldExpiryNs -or
    $result[0].Authority.Claim.Schema -ne 2 -or $result[0].Authority.Claim.AdmissionRef -ne 3 -or
    $result[0].Authority.OriginalEpoch -ne 19 -or $result[0].Authority.ReplacementEpoch -ne 21) {
    throw 'Positive fixture failed: concurrent-matched-observations'
}

$fixture = New-ReplacementFixture
$fixture.Step.Kind = 'ReplacementInsideTimeout'
$tail = $fixture.Host[3].Substring('{"kind":"admittedPeer","sequence":3,'.Length)
$fixture.Host = $fixture.Host[0..2]
Save-ReplacementFixture $fixture
$path = Join-Path $fixture.Sources.LogDirectory $fixture.Sources.HostAuthority
Add-Content -LiteralPath $path -NoNewline -Value '{"kind":"admittedPeer","sequence":3,' -Encoding utf8
$result = @(Read-LiveReplacement -Sources $fixture.Sources -Step $fixture.Step)
if ($result.Count -ne 1 -or !$result[0].Presentation -or $result[0].Contains('Authority')) {
    throw 'Positive fixture failed: readback-before-complete-authority-row'
}
Add-Content -LiteralPath $path -Value $tail -Encoding utf8
$result = @(Read-LiveReplacement -Sources $fixture.Sources -Step $fixture.Step)
if ($result.Count -ne 1 -or $result[0].Authority.ActivationSequence -ne 3 -or
    $result[0].Authority.ActivationTick -ne 81 -or $result[0].Presentation.EvidenceId -cne 'replacement-frame-42-line-3') {
    throw 'Positive fixture failed: immediate-replacement-after-append'
}

$fixture = New-ReplacementFixture
$fixture.Log = $fixture.Log[0..1]
Save-ReplacementFixture $fixture
if (@(Read-LiveReplacement -Sources $fixture.Sources -Step $fixture.Step).Count) { throw 'Extraction alone emitted presentation' }

$fixture = New-ReplacementFixture
$fixture.Host[2] = $fixture.Host[2].Replace('"deadlineBits":"4024000000000000"','"deadlineBits":null').Replace('"oldExpiryNs":null','"oldExpiryNs":950')
Save-ReplacementFixture $fixture
$result = @(Read-LiveReplacement -Sources $fixture.Sources -Step $fixture.Step)
if ($result.Count -ne 1 -or $result[0].Contains('Authority')) { throw 'Absent expiry was substituted' }

$negatives = @(
    @{id='client-process-mismatch'; expected='producer identity mismatch'; change={param($f) $f.ClientHeader=$f.ClientHeader.Replace('"process":103','"process":104')}}
    @{id='host-session-mismatch'; expected='producer identity mismatch'; change={param($f) $f.Host[0]=$f.Host[0].Replace('"sessionId":77','"sessionId":78')}}
    @{id='unrelated-readback-frame'; expected='does not match its extraction'; change={param($f) $f.Log[2]=$f.Log[2].Replace('bevy_frame=42','bevy_frame=43')}}
    @{id='replacement-epoch-mismatch'; expected='does not match its extraction'; change={param($f) $f.Log[1]=$f.Log[1].Replace('epoch=Some(21)','epoch=Some(19)')}}
    @{id='deadline-equality'; expected='do not prove replacement before expiry'; change={param($f) $f.Host[3]=$f.Host[3].Replace('4023FFFFFFFFFFFF','4024000000000000')}}
    @{id='before-retirement'; expected='do not prove replacement before expiry'; change={param($f) $f.Host[3]=$f.Host[3].Replace('"elapsedNs":750','"elapsedNs":699')}}
    @{id='wrong-player'; expected='do not prove replacement before expiry'; change={param($f) $f.Host[3]=$f.Host[3].Replace('"player":40','"player":64')}}
    @{id='timeout-is-not-replacement'; expected='do not prove replacement before expiry'; change={param($f) $f.Host[2]=$f.Host[2].Replace('"replacement"','"timeout"')}}
    @{id='dropped-authority-row'; expected='sequence gap'; change={param($f) $f.Host[3]=$f.Host[3].Replace('"sequence":3','"sequence":4')}}
    @{id='unqualified-authority-footer'; expected='Incomplete replacement authority producer'; change={
        param($f) $f.Host += '{"kind":"end","attempted":4,"written":3,"droppedRecords":1,"complete":false}'
    }}
)
foreach ($case in $negatives) {
    $fixture = New-ReplacementFixture
    $null = & $case.change $fixture
    Save-ReplacementFixture $fixture
    $message = $null
    try { $null = Read-LiveReplacement -Sources $fixture.Sources -Step $fixture.Step } catch { $message = $_.Exception.Message }
    if (!$message -or !$message.Contains($case.expected)) { throw "Negative fixture failed: $($case.id): $message" }
}
function Test-NativeReplacementRows {
    $f = New-ReplacementFixture -InMemory
    $view = @{Epoch=21;BaselineTick=81}
    $seen = Read-LiveReplacementAuthority $f.Host $f.Sources $f.Step $view
    $f.Sources.Terminal = @{Journal=$null}
    if (Read-LiveReplacementAuthority $f.Host $f.Sources $f.Step $view) { throw 'Open journal earned terminal credit' }
    $f.Host += @(
        '{"kind":"hostStop","sequence":4,"tick":90,"appExitCode":0}'
        '{"kind":"end","complete":true,"stopComplete":true,"written":4,"attempted":4,"droppedRecords":0,"incompleteTicks":0,"workerTelemetryDrops":0,"lastTick":90}'
    )
    $binding = @{Run=77;Session=77;Host=101;OldProcess=102;NewProcess=103;OldPeer=501;NewPeer=502
        OldEpoch=19;NewEpoch=21;Player=40;ClockInstance=4;ClockEpoch=5}
    $null = Read-LiveReplacementAuthority $f.Host $f.Sources $f.Step $view
    $journal = $f.Sources.Terminal.Journal
    if ((Read-LiveNativeBeforeExpiry $binding $journal $seen.Claim).Status -cne 'before') { throw 'Closed proof missing' }
    $journal.Rows[2].nativePoint.bits = '4023000000000000'
    $message = $null
    try { $null = Read-LiveNativeBeforeExpiry $binding $journal $seen.Claim } catch { $message = $_.Exception.Message }
    if ($message -notlike '*substitutes exact bits*') { throw 'Mutated terminal point credited' }
    foreach ($i in 2,3) {
        $lines = $f.Host.Clone()
        $lines[$i] = $lines[$i].Replace('nativePoint','omitted')
        if (Read-LiveReplacementAuthority $lines $f.Sources $f.Step $view) { throw 'Absent native point credited' }
    }
    foreach ($case in @(
        @(2,'"oldExpiryNs":null','"oldExpiryNs":750','before expiry'),
        @(3,'"retirementRef":2','"retirementRef":1','reference differs'),
        @(3,'"clockEpoch":5','"clockEpoch":6','clock differs'),
        @(2,'"active"','"disabled"','snapshot'),
        @(2,'4022000000000000','4024000000000000','before expiry')
    )) {
        $lines = $f.Host.Clone()
        $lines[$case[0]] = $lines[$case[0]].Replace($case[1],$case[2])
        $message = $null
        try { $null = Read-LiveReplacementAuthority $lines $f.Sources $f.Step $view } catch { $message = $_.Exception.Message }
        if (!$message -or !$message.Contains($case[3])) { throw "Unexpected native refusal $message" }
    }
}
Test-NativeReplacementRows

function Test-ReplacementReaderTiming {
    # Substitute the line source only so the existing parser and verdicts still run.
    function Read-LiveReplacementPrefix([string] $Directory, [string] $Basename) {
        $fixture.Sources.ObservationClock.ElapsedTicks += 100L
        switch -CaseSensitive ($Basename) {
            'replacement.trace.jsonl' { $fixture.ClientHeader }
            'replacement.log' { $fixture.Log }
            'host.authority.jsonl' { $fixture.Host }
            default { throw "Unexpected in-memory source: $Basename" }
        }
    }

    foreach ($case in 'accepted','missing-frame','malformed-sequence','missing-header','header-only') {
        $fixture = New-ReplacementFixture -InMemory
        $times = [ordered]@{ ticksPerSecond=1000L }
        $fixture.Sources.ObservationTimes = $times
        $fixture.Sources.ObservationClock = @{ElapsedTicks=0L}
        $expected = 'headerRead|baselineRead|frameJoined'
        switch ($case) {
            'missing-frame' {
                $fixture.Log = $fixture.Log[0..1]
                $expected = 'headerRead|baselineRead'
            }
            'malformed-sequence' { $fixture.Host[3] = $fixture.Host[3].Replace('"sequence":3','"sequence":4') }
            'missing-header' {
                $fixture.ClientHeader = @()
                $expected = ''
            }
            'header-only' {
                $fixture.Log = @()
                $expected = 'headerRead'
            }
        }

        $message = $null
        $observed = @()
        try { $observed = @(Read-LiveReplacement -Sources $fixture.Sources -Step $fixture.Step) }
        catch { $message = $_.Exception.Message }
        if ($case -ceq 'accepted') {
            if ($message -or $observed.Count -ne 1 -or $observed[0].Presentation.Frame -ne 42 -or
                $observed[0].Presentation.ReadbackLine -ne 3) { throw "Timing fixture lost the matched frame: $message" }
        } elseif ($case -ceq 'malformed-sequence') {
            if ($observed.Count -or !$message -or !$message.Contains('sequence gap')) {
                throw 'Timing fixture lost the original sequence refusal'
            }
        } elseif ($message -or $observed.Count) {
            throw "Missing data emitted an outcome in timing fixture $case"
        }

        $keys = @($times.Keys | Where-Object { $_ -cne 'ticksPerSecond' })
        if (($keys -join '|') -cne $expected) { throw "Unexpected timing markers in $case" }
        foreach ($key in $keys) {
            $expectedTick = if ($key -ceq 'headerRead') { 100L } else { 200L }
            if ($times[$key] -isnot [long] -or $times[$key] -ne $expectedTick) {
                throw "Incorrect timing coordinate $key in $case"
            }
        }
        if ($case -ceq 'accepted') {
            $null = Read-LiveReplacement -Sources $fixture.Sources -Step $fixture.Step
            if ($times.headerRead -ne 100L -or $times.baselineRead -ne 200L -or $times.frameJoined -ne 200L) {
                throw 'A second reader visit overwrote first observations'
            }
        }
    }
}

Test-ReplacementReaderTiming


[pscustomobject]@{
    Result='pass'
    Positive=@('concurrent-matched-observations','readback-before-complete-authority-row','immediate-replacement-after-append')
    Missing=@('extraction-only','missing-observed-expiry')
    Negative=@($negatives.id)
}
