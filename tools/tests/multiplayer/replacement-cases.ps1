#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../live/session/replacement.ps1"

function New-ReplacementFixture {
    $directory = Join-Path (Get-Location).Path ".data/testing/s1-ev6/$([guid]::NewGuid().ToString('N'))"
    $null = New-Item -ItemType Directory -Path $directory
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
            '{"kind":"admittedPeer","sequence":1,"tick":5,"peer":501,"epoch":19,"player":40,"elapsedNs":20}'
            '{"kind":"retiredPeer","sequence":2,"tick":80,"peer":501,"epoch":19,"player":40,"reason":"replacement","elapsedNs":700,"oldExpiryNs":950}'
            '{"kind":"admittedPeer","sequence":3,"tick":81,"peer":502,"epoch":21,"player":40,"elapsedNs":750}'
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
    $result[0].Authority.ActivatedAtNs -ne 750 -or $result[0].Authority.OldExpiryNs -ne 950 -or
    $result[0].Authority.OriginalEpoch -ne 19 -or $result[0].Authority.ReplacementEpoch -ne 21) {
    throw 'Positive fixture failed: concurrent-matched-observations'
}

$fixture = New-ReplacementFixture
$fixture.Step.Kind = 'ReplacementInsideTimeout'
$fixture.Host = $fixture.Host[0..2]
Save-ReplacementFixture $fixture
$path = Join-Path $fixture.Sources.LogDirectory $fixture.Sources.HostAuthority
Add-Content -LiteralPath $path -NoNewline -Value '{"kind":"admittedPeer","sequence":3,' -Encoding utf8
$result = @(Read-LiveReplacement -Sources $fixture.Sources -Step $fixture.Step)
if ($result.Count -ne 1 -or !$result[0].Presentation -or $result[0].Contains('Authority')) {
    throw 'Positive fixture failed: readback-before-complete-authority-row'
}
Add-Content -LiteralPath $path -Value '"tick":81,"peer":502,"epoch":21,"player":40,"elapsedNs":750}' -Encoding utf8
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
$fixture.Host[2] = $fixture.Host[2].Replace('"oldExpiryNs":950','"oldExpiryNs":null')
Save-ReplacementFixture $fixture
$result = @(Read-LiveReplacement -Sources $fixture.Sources -Step $fixture.Step)
if ($result.Count -ne 1 -or $result[0].Contains('Authority')) { throw 'Absent expiry was substituted' }

$negatives = @(
    @{id='client-process-mismatch'; expected='producer identity mismatch'; change={param($f) $f.ClientHeader=$f.ClientHeader.Replace('"process":103','"process":104')}}
    @{id='host-session-mismatch'; expected='producer identity mismatch'; change={param($f) $f.Host[0]=$f.Host[0].Replace('"sessionId":77','"sessionId":78')}}
    @{id='unrelated-readback-frame'; expected='does not match its extraction'; change={param($f) $f.Log[2]=$f.Log[2].Replace('bevy_frame=42','bevy_frame=43')}}
    @{id='replacement-epoch-mismatch'; expected='does not match its extraction'; change={param($f) $f.Log[1]=$f.Log[1].Replace('epoch=Some(21)','epoch=Some(19)')}}
    @{id='deadline-equality'; expected='do not prove replacement before expiry'; change={param($f) $f.Host[3]=$f.Host[3].Replace('"elapsedNs":750','"elapsedNs":950')}}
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
[pscustomobject]@{
    Result='pass'
    Positive=@('concurrent-matched-observations','readback-before-complete-authority-row','immediate-replacement-after-append')
    Missing=@('extraction-only','missing-observed-expiry')
    Negative=@($negatives.id)
}
