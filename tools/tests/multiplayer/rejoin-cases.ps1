#Requires -Version 7.2
$ErrorActionPreference = 'Stop'

$root = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")
. "$root/tools/live/scenarios/rejoin.ps1"
$registry = Import-PowerShellDataFile -LiteralPath "$root/tools/live/scenarios/rejoin-variants.psd1"
$scratch = Join-Path $root ".data/testing/s1-rp4-$([guid]::NewGuid().ToString('N'))"
[void][IO.Directory]::CreateDirectory($scratch)
function Assert-Refused([string]$Message,[scriptblock]$Action) {
    try { $null = & $Action }
    catch {
        if ($_.Exception.Message -cne $Message) { throw }
        return
    }
    throw "Expected rejection: $Message"
}
function New-FakeRejoinEvidence([string]$ProofId) {
    $overlap = $ProofId -ceq 'concurrent-same-player'
    @{
        ProofId=$ProofId; RunId='offline-fixture'; HostProcess='host-actual'; AnchorTick=3000; DroppedRecords=0
        Lifecycle=@{
            OriginalProcess='old-process'; ReplacementProcess='new-process'
            OriginalStartOrder=1; OriginalExitOrder=if ($overlap) { 4 } else { 2 }
            ReplacementStartOrder=if ($overlap) { 2 } else { 3 }
            ReplacementAttemptOrder=if ($overlap) { 3 } else { 4 }
            OriginalExitKind=if ($overlap) { 'Clean' } else { 'Crash' }
        }
        Host=@{
            Original=@{
                HostProcess='host-actual'; Process='old-process'; Player='B'; Generation=8; Body='lane'
                OwnerGeneration=8; Tick=3094; Xmm=100; Hits=1; ExpiryNs=11000000000L
            }
            Retirement=@{HostProcess='host-actual'; Sequence=31; ElapsedNs=2000000000L; Generation=8; Reason='replaced'}
            Replacement=@{
                HostProcess='host-actual'; Sequence=32; ElapsedNs=2100000000L
                Process='new-process'; Player='B'; Generation=9
            }
            Baseline=@{
                HostProcess='host-actual'; Process='new-process'; Sequence=33; Generation=9; Body='lane'
                Tick=3200; RecipientTick=3200; Xmm=100; RecipientXmm=100; Hits=1; RecipientHits=1
                Revision=22; RecipientRevision=22; CueIds=@(); RecipientFirstBaseline=$true
                OwnerGeneration=$null; RecipientOwnerGeneration=$null
            }
        }
        Motion=@{
            HostProcess='host-actual'; Body='lane'; RecipientProcess='new-process'; RecipientTick=3254; RecipientGeneration=9
            ObservedTicks=@(3200..3254); CueIds=@(); PeakControllingGenerations=1; FinalXmm=110; RecipientXmm=110
            FinalHits=1; RecipientHits=1; FinalOwnerGeneration=9; RecipientOwnerGeneration=9
            FinalRevision=24; RecipientRevision=24; MotionEffects=@(@{Generation=9; Tick=3240; DeltaXmm=10; RequestId=66})
        }
    }
}
$cases = @(
    @{Proof='crash-rejoin-inside-timeout'; Expected='Missing replacement retirement before timeout'; Change={
        param($e) $e.Host.Replacement.ElapsedNs = $e.Host.Original.ExpiryNs
    }}
    @{Proof='crash-rejoin-inside-timeout'; Expected='Missing replacement retirement before timeout'; Change={
        param($e) $e.Host.Retirement.Reason = 'timeout'
    }}
    @{Proof='crash-rejoin-inside-timeout'; Expected='Replacement did not follow the observed crash exit'; Change={
        param($e) $e.Lifecycle.OriginalExitKind = 'Clean'
    }}
    @{Proof='concurrent-same-player'; Expected='No observed live-process overlap'; Change={
        param($e) $e.Lifecycle.OriginalExitOrder = 2; $e.Lifecycle.ReplacementStartOrder = 3
    }}
    @{Proof='concurrent-same-player'; Expected='No observed live-process overlap'; Change={
        param($e) $e.Lifecycle.ReplacementAttemptOrder = 5
    }}
    @{Proof='concurrent-same-player'; Expected='Missing distinct observed process order'; Change={
        param($e) $e.Lifecycle.ReplacementProcess = $e.Lifecycle.OriginalProcess
    }}
    @{Proof='concurrent-same-player'; Expected='Original holding state or replacement generation differs'; Change={
        param($e) $e.Host.Replacement.Player = 'different-player'
    }}
    @{Proof='concurrent-same-player'; Expected='Missing replacement retirement before timeout'; Change={
        param($e) $e.Host.Retirement.HostProcess = 'another-clock'
    }}
    @{Proof='concurrent-same-player'; Expected='Missing replacement retirement before timeout'; Change={
        param($e) $e.Host.Retirement.Sequence = 34
    }}
    @{Proof='concurrent-same-player'; Expected='Replacement baseline disagrees or replayed a cue'; Change={
        param($e) $e.Host.Baseline.CueIds = @(44)
    }}
    @{Proof='concurrent-same-player'; Expected='Replacement baseline disagrees or replayed a cue'; Change={
        param($e) $e.Host.Baseline.RecipientOwnerGeneration = 8
    }}
    @{Proof='concurrent-same-player'; Expected='Missing complete single-effect motion evidence'; Change={
        param($e) $e.Motion.ObservedTicks = @(3201..3254)
    }}
    @{Proof='concurrent-same-player'; Expected='Missing complete single-effect motion evidence'; Change={
        param($e) $e.Motion.MotionEffects += @{Generation=8;Tick=3240;DeltaXmm=-10;RequestId=67}
    }}
    @{Proof='concurrent-same-player'; Expected='Wrong generation or movement request settled'; Change={
        param($e) $e.Motion.MotionEffects[0].Generation = 8
    }}
)
foreach ($case in $cases) {
    $evidence = New-FakeRejoinEvidence $case.Proof
    & $case.Change $evidence
    Assert-Refused $case.Expected { Assert-LiveRejoinEvidence $registry $case.Proof $evidence }
}

foreach ($proof in 'crash-rejoin-inside-timeout','concurrent-same-player') {
    $plan = New-LiveRejoinPlan -Registry $registry -ProofId $proof -AnchorTick 3000 -ScratchDirectory $scratch
    $trace = [Collections.Generic.List[string]]::new()
    $context = @{Trace=$trace}
    $lifecycle = @{
        Start={param($context,$step) $context.Trace.Add("Start $($step.Role)")}
        Wait={
            param($context,$step)
            $context.Trace.Add($step.Signal)
            @{Signal=$step.Signal; EvidenceId='synthetic'; State='Exited'}
        }
        Stop={param($context,$step) $context.Trace.Add("Stop $($step.Role) $($step.Mode)")}
    }
    Invoke-LiveRejoinPlan -Plan $plan -Context $context -Lifecycle $lifecycle
    if ($proof -ceq 'crash-rejoin-inside-timeout') {
        $barrier = 'observed-crash-exit'
        if ($trace.IndexOf('Stop BOriginal Crash') -ge $trace.IndexOf($barrier) -or !$trace.Contains('Stop BOriginal Crash')) {
            throw 'Crash did not precede the replacement barrier'
        }
    } else {
        $barrier = 'observed-original-still-live'
        if ($trace.Contains('Stop BOriginal Clean') -or !$trace.Contains('original-stop-state')) {
            throw 'Already exited original was stopped again'
        }
    }
    if (!$trace.Contains($barrier) -or $trace.IndexOf($barrier) -ge $trace.IndexOf('Start BReplacement')) {
        throw 'Replacement bypassed the observed barrier'
    }
    $proofResult = Assert-LiveRejoinEvidence $registry $proof (New-FakeRejoinEvidence $proof)
    if ($proofResult.MotionTick -ne 3240) { throw 'Wrong qualified proof fixture' }
    $lifecycle.Wait = {param($context,$step) @{Signal=$step.Signal}}
    Assert-Refused 'Missing observed rejoin barrier: host-ready' { Invoke-LiveRejoinPlan $plan $context $lifecycle }
}

"Passed two rejoin plans and $($cases.Count) disproof fixtures. Inputs: $scratch"
