#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
$tools = (Resolve-Path "$PSScriptRoot/../..").Path
. "$tools/live/scenarios/plan.ps1"
. "$tools/live/scenarios/full-display.ps1"
. "$tools/live/session/protocol.ps1"
. "$tools/live/session/viewer-display.ps1"
. "$tools/live/session/full-viewer-display.ps1"
. "$tools/live/session/full-display-binding.ps1"
$root = Split-Path -Parent $tools
$scratch = Join-Path $root ".data/testing/full-display-readiness-$([guid]::NewGuid().ToString('N'))"
[void][IO.Directory]::CreateDirectory($scratch)
$scenario = Import-PowerShellDataFile "$tools/live/scenarios/first-playable.psd1"
$hash = 'A'*64
$pins = @{Commit='a'*40;ProtocolSha256=$hash;HookSha256=$hash;ArtifactSha256=@{client=$hash;server=$hash;worker=$hash;module=$hash}}
$plan = New-LiveScenarioPlan $scenario $pins $scratch 4000
$plan.FullDisplay = New-LiveFullDisplaySchedule $plan 4000
$planBytes = $plan | ConvertTo-Json -Compress -Depth 14
if (($plan.FullDisplay.Requests.PriorTick -join '/') -cne '5214/5294/5376' -or
    ($plan.FullDisplay.Requests.WakeTick -join '/') -cne '5240/5320/5400' -or
    ($plan.FullDisplay.Requests.BeforeTick -join '/') -cne '5280/5360/5440' -or
    ($plan.FullDisplay.Requests.SampleTick -join '/') -cne '5294/5376/5469') { throw 'Original wake, prior or fence differs' }

function New-ReadinessFixture {
    $hostPath = Join-Path $scratch 'host.jsonl'
    $active = @{Host=@{record=@{role='Host';attempt=1;identity=100;authority='host.jsonl'}}}
    $phases = @()
    $rows = @(
        @{kind='authorityCapture';runId=9;sessionId=9;schemaVersion=1;process=100}
        @{kind='laneCommit';sequence=1;tick=1300;snapshotStatus='observed';snapshot=@{bodyId=17}}
    )
    foreach ($role in 'A','B') {
        $isB = $role -ceq 'B'
        $tick = if ($isB) { 4755 } else { 4010 }
        $sequence = if ($isB) { 4 } else { 2 }
        $epoch = if ($isB) { 2 } else { 1 }
        $peer = 40 + $epoch
        $player = 70 + $epoch
        $process = 100 + $epoch
        $x = if ($isB) { 100 } else { -100 }
        $owner = if ($isB) { 71 }
        $ownerText = if ($isB) { 'Some(71)' } else { 'None' }
        $contacts = if ($isB) { 1 } else { 0 }
        $signal = if ($isB) { 'b-first-join' } else { 'a-baseline' }
        $active[$role] = @{record=@{role=$role;attempt=1;identity=$process;log="$role.log";trace="$role.jsonl";baselineEpoch=$epoch}}
        $phases += @{signal=$signal;role=$role;attempt=1;process=$process;log="$role.log";line=2;tick=$tick;epoch=$epoch}
        $header = @{kind='capture';role='client';schemaVersion=1;runId=9;sessionId=9;process=$process} | ConvertTo-Json -Compress
        [IO.File]::WriteAllLines((Join-Path $scratch "$role.jsonl"),[string[]]@($header))
        [IO.File]::WriteAllLines((Join-Path $scratch "$role.log"),[string[]]@(
            'initializing'
            "client_observation local_us=123 epoch=$epoch tick=$tick body_id=17 position_mm=[$x, 0, 0] owner=$ownerText revision=$contacts contacts=$contacts baseline=true"
        ))
        $rows += @{kind='admittedPeer';sequence=$sequence;tick=$tick-5;epoch=$epoch;peer=$peer;player=$player}
        $rows += @{kind='publishState';sequence=$sequence+1;tick=$tick;epoch=$epoch;peer=$peer
            state=@{bodyId=17;positionMm=@($x,0,0);owner=$owner;revision=$contacts;contacts=$contacts}}
    }
    @{
        Context=@{mode='Full';identity=9;paths=@{logs=$scratch};active=$active;children=@($active.Values);phases=$phases}
        HostPath=$hostPath; Rows=$rows
    }
}

function Write-ReadinessRows($Fixture,$Rows) {
    [IO.File]::WriteAllLines($Fixture.HostPath,[string[]]@($Rows | ForEach-Object { ConvertTo-Json $_ -Compress -Depth 8 }))
}

# Fake process checks, clock and one wait. The actual file parser and binding run unchanged.
function Assert-LiveTime($Context) {
    $script:watchChecks++
    if ($script:watchChecks -gt $script:watchLimit) { throw 'Session deadline expired' }
}
function Get-LiveHostTick($Context) {
    if (!$script:ticks.Count) { throw 'Unexpected fake Host tick request' }
    $script:ticks.Dequeue()
}
function Start-Sleep([int]$Milliseconds) {
    if ($Milliseconds -ne 100 -or $script:waits -ge 2) { throw 'Unexpected fake wait' }
    $script:waits++
    if ($script:onWait) { & $script:onWait }
}
function Reset-ReadinessClock($Values,[int]$Limit=10,[scriptblock]$OnWait) {
    $script:watchChecks=0
    $script:watchLimit=$Limit
    $script:waits=0
    $script:onWait=$OnWait
    $script:ticks=[Collections.Generic.Queue[long]]::new()
    foreach ($value in $Values) { $script:ticks.Enqueue($value) }
}
function Assert-ReadinessRefusal($Name,$Diagnostic,[int]$Waits) {
    try { $null = Wait-LiveFullDisplayBinding $f.Context $plan 1300 2700 }
    catch {
        if (!$_.Exception.Message.Contains($Diagnostic) -or $script:waits -ne $Waits) { throw }
        "PASS $Name"
        return
    }
    throw "Unexpected success: $Name"
}
function Assert-OriginalBinding($Value) {
    if ($Value.Expected.host -ne 100 -or $Value.Expected.session -cne '9' -or $Value.Expected.viewer_b -ne 72 -or
        $Value.Audiences.A.Process -ne 101 -or $Value.Audiences.B.Process -ne 102 -or
        $Value.Admission.tick -ne 4750 -or $Value.Admission.sequence -ne 4 -or
        $Value.Audiences.B.BaselinePublication -ne 5 -or $Value.ContainsKey('Accepted') -or
        ($plan | ConvertTo-Json -Compress -Depth 14) -cne $planBytes) { throw 'Binding or pinned plan changed' }
}

$f = New-ReadinessFixture
Write-ReadinessRows $f $f.Rows
Reset-ReadinessClock @(4755,4756)
Assert-OriginalBinding (Wait-LiveFullDisplayBinding $f.Context $plan 1300 2700)
if ($waits) { throw 'Already available evidence waited' }
'PASS existing complete evidence'

Write-ReadinessRows $f $f.Rows[0..4]
$row = ConvertTo-Json $f.Rows[5] -Compress -Depth 8
$partial = 19
[IO.File]::AppendAllText($f.HostPath,$row.Substring(0,$partial))
Reset-ReadinessClock @(4755,4756,4757,4758) -OnWait {
    [IO.File]::AppendAllText($f.HostPath,$row.Substring($partial) + [char]10)
}
Assert-OriginalBinding (Wait-LiveFullDisplayBinding $f.Context $plan 1300 2700)
if ($waits -ne 1) { throw 'Expected one bounded retry' }
'PASS delayed original publication completed across two writes'

Write-ReadinessRows $f $f.Rows[0..3]
Reset-ReadinessClock @(4755,4756,4757,4758) -OnWait { Write-ReadinessRows $f $f.Rows }
Assert-OriginalBinding (Wait-LiveFullDisplayBinding $f.Context $plan 1300 2700)
if ($waits -ne 1) { throw 'Expected one bounded retry for the same B tail' }
'PASS delayed timed admission and original B publication'

$withoutAdmission = $f.Rows[5].Clone(); $withoutAdmission.sequence = 4
Write-ReadinessRows $f ($f.Rows[0..3] + $withoutAdmission)
Reset-ReadinessClock @(4755)
Assert-ReadinessRefusal 'publication contradicts missing timed admission' 'B D29 timed admission' 0

Write-ReadinessRows $f $f.Rows[0..4]
Reset-ReadinessClock @(4755,4756) -Limit 2
Assert-ReadinessRefusal 'never ready by existing watchdog' 'Session deadline expired' 1

Reset-ReadinessClock @(4755,4756,5240) -OnWait { Write-ReadinessRows $f $f.Rows }
Assert-ReadinessRefusal 'ready only at first wake' 'unavailable before the original wake' 1

Reset-ReadinessClock @(5239,5240)
Assert-ReadinessRefusal 'expired during complete read' 'unavailable before the original wake' 0

Write-ReadinessRows $f $f.Rows[0..4]
[IO.File]::AppendAllText($f.HostPath,'{"kind":' + [char]10)
Reset-ReadinessClock @(4755)
Assert-ReadinessRefusal 'malformed complete row' 'JSON' 0

$f = New-ReadinessFixture
$f.Rows[5].peer = 99
Write-ReadinessRows $f $f.Rows
Reset-ReadinessClock @(4755)
Assert-ReadinessRefusal 'contradictory complete B publication' 'B D29 baseline publication' 0

$f = New-ReadinessFixture
$duplicate = $f.Rows[5].Clone(); $duplicate.sequence = 6
Write-ReadinessRows $f ($f.Rows + $duplicate)
Reset-ReadinessClock @(4755)
Assert-ReadinessRefusal 'duplicate complete B publication' 'B D29 baseline publication' 0

$duplicate.peer = 99
Write-ReadinessRows $f ($f.Rows + $duplicate)
Reset-ReadinessClock @(4755)
Assert-ReadinessRefusal 'matching and contradictory B publications' 'Contradictory Full display' 0

$f = New-ReadinessFixture
Write-ReadinessRows $f $f.Rows
$f.Context.active.B = @{record=$f.Context.active.B.record.Clone()}
Reset-ReadinessClock @(4755)
Assert-ReadinessRefusal 'replaced original record' 'original changed' 0

$f = New-ReadinessFixture
Write-ReadinessRows $f $f.Rows
$f.Context.mode = 'GameplayZero'
Reset-ReadinessClock @(4755)
Assert-ReadinessRefusal 'selected route cannot use Full binding' 'out of phase' 0
