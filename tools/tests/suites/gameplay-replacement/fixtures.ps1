$gameplayFixtures = [IO.Path]::GetFullPath("$PSScriptRoot/../../multiplayer")
$ErrorActionPreference = 'Stop'
. "$gameplayFixtures/../../live/session/replacement.ps1"

function New-ReplacementFixture([switch] $InMemory) {
    $directory = 'in-memory'
    if (!$InMemory) {
        $directory = Join-Path $Inputs.CaseDirectory 'evidence'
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

function Assert-ReplacementRefused($case) {
    $fixture = New-ReplacementFixture
    $null = & $case.change $fixture
    Save-ReplacementFixture $fixture
    $message = $null
    try { $null = Read-LiveReplacement -Sources $fixture.Sources -Step $fixture.Step } catch { $message = $_.Exception.Message }
    if (!$message -or !$message.Contains($case.expected)) { throw "Negative fixture failed: $($case.id): $message" }
}
function Assert-NativeReplacementMutation([object[]] $case) {
    $f = New-ReplacementFixture -InMemory
    $view = @{Epoch=21;BaselineTick=81}
    $f.Sources.Terminal = @{Journal=$null}
    $f.Host += @(
        '{"kind":"hostStop","sequence":4,"tick":90,"appExitCode":0}'
        '{"kind":"end","complete":true,"stopComplete":true,"written":4,"attempted":4,"droppedRecords":0,"incompleteTicks":0,"workerTelemetryDrops":0,"lastTick":90}'
    )
    $lines = $f.Host.Clone()
    $lines[$case[0]] = $lines[$case[0]].Replace($case[1],$case[2])
    $message = $null
    try { $null = Read-LiveReplacementAuthority $lines $f.Sources $f.Step $view } catch { $message = $_.Exception.Message }
    if (!$message -or !$message.Contains($case[3])) { throw "Unexpected native refusal $message" }
}
function Assert-ReplacementTiming([string] $case, [scriptblock] $Change, [string] $expected) {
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

    $fixture = New-ReplacementFixture -InMemory
    $times = [ordered]@{ ticksPerSecond=1000L }
    $fixture.Sources.ObservationTimes = $times
    $fixture.Sources.ObservationClock = @{ElapsedTicks=0L}
    $null = & $Change $fixture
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
