#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
$tools = Join-Path $PSScriptRoot '../..'
. "$tools/live/scenarios/rejoin.ps1"
. "$tools/live/session/evidence.ps1"
. "$tools/live/session/replacement.ps1"
. "$tools/live/session/observations.ps1"
. "$tools/live/session/variants.ps1"

$registryPath = Join-Path $tools 'live/scenarios/rejoin-variants.psd1'
$registry = Import-PowerShellDataFile -LiteralPath $registryPath
$registrySha = (Get-FileHash -LiteralPath $registryPath).Hash
$workspace = (Resolve-Path -LiteralPath (Join-Path $tools '..')).ProviderPath
if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process')) {
    . "$PSScriptRoot/fixture-slot.ps1"
    $fixtureRoot = Get-FixtureScratch 'test-live-variants' 'variants'
} else {
    $fixtureRoot = Join-Path $workspace ('.data/testing/s1-ti5-' + [Guid]::NewGuid().ToString('N'))
}
[void][IO.Directory]::CreateDirectory($fixtureRoot)

function New-FakeVariantProcess([string] $Role, [int] $Attempt, [int] $Identity) {
    @{
        process=@{HasExited=$false; ExitCode=$null; ExitTime=$null}
        record=@{
            role=$Role; attempt=$Attempt; identity=$Identity; pid=500+$Identity
            startedAt='2026-01-01T00:00:00.0000000Z'; log="$Role.log"; authority="$Role.authority.jsonl"
        }
    }
}

# Fixtures supply fake metadata only. No real process layer is loaded.
function Set-FakeVariantExit($Child, [int] $Code) {
    $Child.process.HasExited = $true
    $Child.process.ExitCode = $Code
    $Child.process.ExitTime = [DateTime]::UtcNow
}
function Assert-LiveTime($Context) {
    foreach ($child in $Context.active.Values) {
        if ($child.process.HasExited) { throw 'Fake active process exited before wait' }
    }
}
function Get-LiveHostTick($Context) { $Context.fake.Tick }
function Stop-LiveRole($Context, $Role, $Mode, $BeforeTick) {
    Assert-LiveTime $Context
    $child = $Context.active[$Role]
    Set-FakeVariantExit $child $(if ($Mode -ceq 'Crash') { 1 } else { 0 })
    $child.record.stopDiagnostics = @{verdict=if ($Mode -ceq 'Crash') { 'crash-exit' } else { 'ordinary-exit' }}
    $Context.active.Remove($Role)
}
function Wait-LiveSignal($Context, $Signal, $Selector) {
    Assert-LiveTime $Context
    $record = $Context.active[$Selector.SourceRole].record
    if ($Selector.Kind -ceq 'FirstBaseline') {
        $record.baselineEpoch = if ($Selector.SourceRole -ceq 'B') { 701 } else { 702 }
    }
    $Context.phases.Add(@{
        signal=$Signal; role=$record.role; attempt=$record.attempt; process=$record.identity
        log=$record.log; line=$Context.phases.Count+1; epoch=$record.baselineEpoch
        tick=if ($Selector.Kind -ceq 'FirstBaseline') { $Selector.ByTick - 1 } else { $Selector.Tick }
    })
}

$start = {
    param($ctx,$step,$processRole)
    $child = New-FakeVariantProcess $processRole $step.Attempt (30 + $step.Attempt)
    $ctx.children.Add($child)
    $ctx.active[$processRole] = $child
}
function Get-FakeAuthorityRows {
    @(
        '{"kind":"authorityCapture","schemaVersion":1,"runId":122,"sessionId":122,"process":22}'
        '{"kind":"admittedPeer","sequence":1,"tick":680,"peer":501,"epoch":701,"player":40,"elapsedNs":20,"clockInstance":4,"clockEpoch":5,"nativePoint":{"kind":"event-point","bits":"4010000000000000","clockInstance":4,"clockEpoch":5,"retirementRef":null}}'
        '{"kind":"retiredPeer","sequence":2,"tick":806,"peer":501,"epoch":701,"player":40,"reason":"replacement","elapsedNs":700,"oldExpiryNs":null,"nativeSnapshot":{"kind":"in-force-at-retirement","timerState":"active","deadlineBits":"4024000000000000","clockInstance":4,"clockEpoch":5},"nativePoint":{"kind":"event-point","bits":"4022000000000000","clockInstance":4,"clockEpoch":5}}'
        '{"kind":"admittedPeer","sequence":3,"tick":807,"peer":502,"epoch":702,"player":40,"elapsedNs":750,"clockInstance":4,"clockEpoch":5,"nativePoint":{"kind":"event-point","bits":"4023FFFFFFFFFFFF","clockInstance":4,"clockEpoch":5,"retirementRef":2}}'
        '{"kind":"hostStop","sequence":4,"tick":900,"appExitCode":0}'
        '{"kind":"end","complete":true,"stopComplete":true,"written":4,"attempted":4,"droppedRecords":0,"incompleteTicks":0,"workerTelemetryDrops":0,"lastTick":900}'
    )
}

function Read-FakeReplacement($Sources, $Step) {
    $fixture = $fixtureContext
    $old = $fixture.rejoin.Children.BOriginal
    if ($fixture.fake.LatePresentation) { Set-FakeVariantExit $old 1 }
    if ($fixture.fake.MissingProducer) { return }
    $attempt = $Sources.ReplacementProcess
    if ($fixture.fake.WrongProcess) { $attempt++ }
    $lines = Get-FakeAuthorityRows
    if ($fixture.fake.ExpiryEquality) { $lines[3] = $lines[3].Replace('4023FFFFFFFFFFFF','4024000000000000') }
    if ($Sources.Terminal) {
        $bytes = [Text.Encoding]::UTF8.GetBytes(($lines -join "`n") + "`n")
        $Sources.Terminal.Sha256 = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
    } else { $lines = $lines[0..3] }
    if ($fixture.fake.ExitAfterPresentation -and $fixture.fake.Reads -eq 0) {
        $fixture.fake.Reads++
        return @{Presentation=@{Process=$attempt; Attempt=2; EvidenceId='replacement-frame-42-line-5';Frame=42;Epoch=702;BaselineTick=809;Tick=809;BaselineLine=2;ExtractionLine=4;ReadbackLine=5}}
    }
    if ($fixture.fake.ExitAfterPresentation -and !$Sources.Terminal) { Set-FakeVariantExit $old 0 }
    @{
        Presentation=@{Process=$attempt; Attempt=2; EvidenceId='replacement-frame-42-line-5';Frame=42;Epoch=702;BaselineTick=809;Tick=809;BaselineLine=2;ExtractionLine=4;ReadbackLine=5}
        Authority=(Read-LiveReplacementAuthority $lines $Sources $Step @{Epoch=702;BaselineTick=809})
    }
}

function Test-RejoinObserverRows {
    $old = @{identity=31}
    $new = @{identity=32;attempt=2}
    $frame = @{Process=32;Attempt=2;EvidenceId='replacement-frame-42-line-5';Frame=42;Epoch=702
        BaselineTick=809;Tick=809;BaselineLine=2;ExtractionLine=4;ReadbackLine=5}
    $joined = $frame + @{Order=1;Kind='FrameJoined';At=100L}
    $live = @{Order=2;Kind='OriginalLive';At=101L;Process=31;HasExited=$false}
    $exit = @{Order=1;Kind='OriginalExited';At=98L;Process=31;HasExited=$true}
    $start = @{Order=2;Kind='ReplacementStarting';At=99L;Process=31}
    $last = $joined.Clone()
    $last.Order = 3
    Assert-RejoinObserverRows @($joined,$live) $old $new $frame $false
    Assert-RejoinObserverRows @($exit,$start,$last) $old $new $frame $true
    foreach ($case in @(
        @{Rows=@($joined);Error='Missing rejoin observer rows'}
        @{Rows=@($live,$joined);Error='Invalid rejoin observer order'}
        @{Index=1;Key='At';Value=100L;Error='Invalid rejoin observer order'}
        @{Index=1;Key='Process';Value=32;Error='Wrong original observer instance'}
        @{Index=0;Key='Frame';Value=43;Error='Rejoin frame binding differs'}
        @{Index=1;Key='HasExited';Value=$true;Error='Original lifetime not observed'}
        @{Index=1;Key='HasExited';Value=$null;Error='Original lifetime not observed'}
        @{Crash=$true;Index=0;Key='HasExited';Value=$false;Error='Original lifetime not observed'}
        @{Crash=$true;Index=1;Key='At';Value=97L;Error='Invalid rejoin observer order'}
    )) {
        $rows = @($joined.Clone(),$live.Clone())
        if ($case.Crash) { $rows = @($exit.Clone(),$start.Clone(),$last.Clone()) }
        if ($case.Rows) { $rows = $case.Rows } else { $rows[$case.Index][$case.Key] = $case.Value }
        $errorText = $null
        try { Assert-RejoinObserverRows $rows $old $new $frame ([bool]$case.Crash) }
        catch { $errorText = $_.Exception.Message }
        if ($errorText -cne $case.Error) { throw "Unexpected observer result for $($case.Error): $errorText" }
    }
}
Test-RejoinObserverRows

$fixtureCases = [ordered]@{
    'immediate-after-crash'=@{Proof='crash-rejoin-inside-timeout'}
    'concurrent-original-exits'=@{Proof='concurrent-same-player'; ExitAfterPresentation=$true}
    'concurrent-original-cleans'=@{Proof='concurrent-same-player'}
    'late-presentation'=@{Proof='concurrent-same-player'; LatePresentation=$true; Error='*lacked observed overlap*'}
    'expired-replacement'=@{Proof='crash-rejoin-inside-timeout'; ExpiryEquality=$true; Error='*before expiry*'}
    'missing-producer'=@{Proof='concurrent-same-player'; MissingProducer=$true; Error='*missed the host tick deadline*'}
    'wrong-presentation-process'=@{Proof='concurrent-same-player'; WrongProcess=$true; Error='*does not match the replacement process*'}
    'wrong-registry-pin'=@{Proof='concurrent-same-player'; WrongPin=$true; Error='*registry differs*'}
}
foreach ($name in $fixtureCases.Keys) {
    $case = $fixtureCases[$name]
    $scratch = Join-Path $fixtureRoot $name
    [void][IO.Directory]::CreateDirectory($scratch)
    $hostChild = New-FakeVariantProcess 'Host' 1 22
    $fixtureContext = @{
        clock=[Diagnostics.Stopwatch]::StartNew()
        runId=$name; identity=122; active=@{Host=$hostChild}; paths=@{validation=$scratch; testing=$scratch; logs=$scratch}
        children=[Collections.Generic.List[object]]::new(); phases=[Collections.Generic.List[object]]::new()
        fake=$case.Clone()
    }
    $fixtureContext.children.Add($hostChild)
    $fixtureContext.fake.Tick = 500
    $fixtureContext.fake.Reads = 0
    $plan = New-LiveRejoinPlan -Registry $registry -ProofId $case.Proof -AnchorTick 600 -ScratchDirectory $scratch
    $pin = if ($case.WrongPin) { 'F' * 64 } else { $registrySha }
    $reader = {
        param($sources,$step)
        if ($fixtureContext.fake.MissingProducer) { $fixtureContext.fake.Tick = $step.ByTick + 1 }
        Read-FakeReplacement $sources $step
    }
    $rejected = $false
    try {
        $lifecycle = New-LiveRejoinLifecycle -Context $fixtureContext -Plan $plan -ProofId $case.Proof -RegistryFile $registryPath -RegistrySha256 $pin -StartOwned $start -ReadReplacement $reader
        Invoke-LiveRejoinPlan -Plan $plan -Context $fixtureContext -Lifecycle $lifecycle
    } catch {
        if (!$case.Error -or $_.Exception.Message -cnotlike $case.Error) { throw }
        $rejected = $true
    }
    if ($case.Error -and !$rejected) { throw "Fixture $name unexpectedly succeeded" }
    if ($fixtureContext.rejoin) {
        $times = $fixtureContext.rejoin.Timing
        if ($case.MissingProducer) {
            if (!$times.Contains('startReturned') -or $times.cutoffHostTick -ne 811 -or
                $times.Contains('presented') -or $times.Contains('authorityMatched') -or
                $times.Contains('baselineMatched')) { throw 'Missing producer credited as a replacement' }
        } elseif (!$rejected) {
            $order = @('hold')
            if ($case.Proof -ceq 'crash-rejoin-inside-timeout') { $order += 'stopEntered','stopReturned' }
            elseif ($times.Contains('stopEntered')) { throw 'Concurrent case used crash timing' }
            $order += 'barrier','startEntered','startReturned','presented','authorityMatched','baselineMatched'
            $previous = -1L
            foreach ($key in $order) {
                if ($times[$key] -isnot [long] -or $times[$key] -lt $previous) { throw "Missing or reversed timing $key" }
                $previous = $times[$key]
            }
        }
    }
    if ($fixtureContext.rejoin) {
        if (!$rejected) {
            if ($fixtureContext.rejoin.NativeStatus -cne 'provisional') { throw 'Prefix credited as terminal' }
            $lines = Get-FakeAuthorityRows
            $admissions = @($lines[1],$lines[3] | ConvertFrom-Json -AsHashtable)
            Confirm-LiveVariantAdmissions $fixtureContext $admissions
            if ($fixtureContext.rejoin.NativeStatus -cne 'before') { throw 'Closed witness missing' }
        }
        $saved = Write-LiveRejoinCollection $fixtureContext (!$rejected)
        $record = Get-Content -LiteralPath $saved.Path -Raw | ConvertFrom-Json -AsHashtable
        if ($record.CollectionComplete -eq $rejected -or $record.ProofId -cne $case.Proof -or $record.RunId -cne $name) {
            throw "Fixture $name collection identity differs"
        }
        if (!$rejected) {
            $observerPath = Join-Path $scratch 'rejoin-observer.json'
            if ($record.ObserverSha256 -cne (Get-FileHash $observerPath).Hash) { throw 'Observer digest differs' }
            $order = $record.Lifecycle
            if ($record.Processes.Count -ne 3 -or $order.OriginalProcess -ne 31 -or $order.ReplacementProcess -ne 32 -or
                $order.ReplacementAttemptOrder -le $order.ReplacementStartOrder) { throw 'Missing observed fixture order' }
            if ($case.Proof -ceq 'crash-rejoin-inside-timeout') {
                if ($order.OriginalExitKind -cne 'Crash' -or $order.OriginalExitOrder -ge $order.ReplacementStartOrder) {
                    throw 'Immediate variant collected the wrong exit order'
                }
            } else {
                $exitKind = if ($case.ExitAfterPresentation) { 'ObservedExit' } else { 'Clean' }
                if ($order.OriginalExitKind -cne $exitKind -or $order.ReplacementAttemptOrder -ge $order.OriginalExitOrder -or
                    !@($record.Phases | Where-Object signal -CEQ 'variant-replacement-final-recipient').Count) {
                    throw 'Concurrent variant lost the overlap or recipient checkpoint'
                }
            }
        }
    }
    [pscustomobject]@{ Case=$name; Verdict='pass'; Observed=if ($rejected) { 'expected refusal' } else { 'collection' } }
}
"Fixtures: $fixtureRoot"
