#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
$tools = Join-Path $PSScriptRoot '../..'
. "$tools/live/scenarios/rejoin.ps1"
. "$tools/live/session/evidence.ps1"
. "$tools/live/session/variants.ps1"

$registryPath = Join-Path $tools 'live/scenarios/rejoin-variants.psd1'
$registry = Import-PowerShellDataFile -LiteralPath $registryPath
$registrySha = (Get-FileHash -LiteralPath $registryPath).Hash
$workspace = (Resolve-Path -LiteralPath (Join-Path $tools '..')).ProviderPath
$fixtureRoot = Join-Path $workspace ('.data/testing/s1-ti5-' + [Guid]::NewGuid().ToString('N'))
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
function Read-FakeReplacement($Sources, $Step) {
    $fixture = $fixtureContext
    $old = $fixture.rejoin.Children.BOriginal
    if ($fixture.fake.LatePresentation) { Set-FakeVariantExit $old 1 }
    if ($fixture.fake.MissingProducer) { return }
    $attempt = $Sources.ReplacementProcess
    if ($fixture.fake.WrongProcess) { $attempt++ }
    $elapsed = if ($fixture.fake.ExpiryEquality) { 2500 } else { 2000 }
    if ($fixture.fake.ExitAfterPresentation -and $fixture.fake.Reads -eq 0) {
        $fixture.fake.Reads++
        return @{Presentation=@{Process=$attempt; Attempt=2; EvidenceId='client.log:5'}}
    }
    if ($fixture.fake.ExitAfterPresentation) { Set-FakeVariantExit $old 0 }
    @{
        Presentation=@{Process=$attempt; Attempt=2; EvidenceId='client.log:5'}
        Authority=@{
            EvidenceId='host.authority.jsonl:20'; HostProcess=$Sources.HostProcess
            OriginalProcess=$Sources.OriginalProcess; ReplacementProcess=$Sources.ReplacementProcess
            OriginalEpoch=701; ReplacementEpoch=702; Player=9; RetirementSequence=19; ActivationSequence=20
            RetiredAtNs=1999; ActivatedAtNs=$elapsed; OldExpiryNs=2500; ActivationTick=$Step.ByTick-3; Reason='replacement'
        }
    }
}

$fixtureCases = [ordered]@{
    'immediate-after-crash'=@{Proof='crash-rejoin-inside-timeout'}
    'concurrent-original-exits'=@{Proof='concurrent-same-player'; ExitAfterPresentation=$true}
    'concurrent-original-cleans'=@{Proof='concurrent-same-player'}
    'late-presentation'=@{Proof='concurrent-same-player'; LatePresentation=$true; Error='*lacked observed overlap*'}
    'expired-replacement'=@{Proof='crash-rejoin-inside-timeout'; ExpiryEquality=$true; Error='*before timeout*'}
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
        $saved = Write-LiveRejoinCollection $fixtureContext (!$rejected)
        $record = Get-Content -LiteralPath $saved.Path -Raw | ConvertFrom-Json -AsHashtable
        if ($record.CollectionComplete -eq $rejected -or $record.ProofId -cne $case.Proof -or $record.RunId -cne $name) {
            throw "Fixture $name collection identity differs"
        }
        if (!$rejected) {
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
