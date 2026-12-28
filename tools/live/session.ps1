#Requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string] $ScenarioFile,
    [Parameter(Mandatory)][string] $ConnectionHooks,
    [string] $PinsFile,
    [ValidateSet('Full','EarlyMovement','RejoinVariant','Protocol')][string] $Mode = 'Full',
    [ValidatePattern('\A[0-9A-Fa-f]{64}\z')][string] $IncompatibleSha256,
    [ValidateSet('crash-rejoin-inside-timeout','concurrent-same-player')][string] $Variant,
    [string] $VariantRegistryFile,
    [ValidatePattern('\A[0-9A-F]{64}\z')][string] $VariantRegistrySha256,
    [string] $Bind = '127.0.0.1:24061',
    [ValidateLength(1,40)][ValidatePattern('(?-i:\A[a-z0-9]+(?:-[a-z0-9]+)*\z)')][string] $RunLabel = 'two-clients',
    [ValidateRange(10,3600)][int] $TimeoutSeconds = 300
)
$ErrorActionPreference = 'Stop'
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'The first graphical session requires Windows x64'
}
if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process')) {
    throw 'The first graphical session requires primary role artifacts'
}
$endpoint = $null
if (![Net.IPEndPoint]::TryParse($Bind, [ref]$endpoint) -or
    !$endpoint.Port -or ![Net.IPAddress]::IsLoopback($endpoint.Address)) { throw 'Use an explicit loopback endpoint and port' }

$tools = Split-Path -Parent $PSScriptRoot
. "$tools/workspace.ps1"
. "$PSScriptRoot/session/processes.ps1"
. "$PSScriptRoot/session/observations.ps1"
. "$PSScriptRoot/session/evidence.ps1"
. "$PSScriptRoot/session/early-movement.ps1"
$modeIsVariant = $Mode -eq 'RejoinVariant'
$modeIsEarly = $Mode -eq 'EarlyMovement'
$modeIsProtocol = $Mode -eq 'Protocol'
$usesEarlyPrefix = $modeIsEarly -or $modeIsProtocol
if ($modeIsProtocol -ne [bool]$IncompatibleSha256) { throw 'IncompatibleSha256 is required only in Protocol mode' }
if ($modeIsVariant) {
    if (!$Variant -or !$VariantRegistryFile -or !$VariantRegistrySha256) { throw 'RejoinVariant requires a proof ID, registry file and reviewed SHA-256' }
} elseif ($Variant -or $VariantRegistryFile -or $VariantRegistrySha256) {
    throw 'Variant arguments require RejoinVariant mode'
}
$scenarioPath = (Resolve-Path -LiteralPath $ScenarioFile).ProviderPath
$hooksPath = (Resolve-Path -LiteralPath $ConnectionHooks).ProviderPath
if (!$PinsFile) { $PinsFile = [IO.Path]::ChangeExtension($scenarioPath, '.pins.psd1') }
$pinsPath = (Resolve-Path -LiteralPath $PinsFile).ProviderPath
$pinsDigest = (Get-FileHash -LiteralPath $pinsPath).Hash
$scenarioDigest = (Get-FileHash -LiteralPath $scenarioPath).Hash
$scenario = Import-PowerShellDataFile -LiteralPath $scenarioPath
$pins = Import-PowerShellDataFile -LiteralPath $pinsPath
$planner = Join-Path $PSScriptRoot 'scenarios/plan.ps1'
if ($scenario.Experience -cne 'movement' -or !$scenario.Steps -or !$scenario.BlankSteps -or !$scenario.BeforeB -or
    $pins.ScenarioSha256 -cne $scenarioDigest -or $pins.PlannerSha256 -cne (Get-FileHash -LiteralPath $planner).Hash -or
    $pins.HookSha256 -cne (Get-FileHash -LiteralPath $hooksPath).Hash -or
    $pins.ProtocolSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
    $pins.SourceSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
    $pins.StageManifestSha256 -cnotmatch '\A[0-9A-F]{64}\z') { throw 'Reviewed source, stage, scenario, planner, protocol or hook pins are missing or differ' }
$pinTool = Join-Path $PSScriptRoot 'pins.ps1'
& $pinTool -VerifySource -Commit $pins.Commit -ExpectedSourceSha256 $pins.SourceSha256
if ($modeIsVariant) {
    $registryPath = (Resolve-Path -LiteralPath $VariantRegistryFile).ProviderPath
    if ((Get-FileHash -LiteralPath $registryPath).Hash -cne $VariantRegistrySha256) { throw 'Variant registry differs from the reviewed pin' }
    $registry = Import-PowerShellDataFile -LiteralPath $registryPath
    if ($registry.Scope -cne 'windows-live-rejoin-variants' -or !$registry.Variants.ContainsKey($Variant)) { throw 'Unknown variant in the reviewed registry' }
    $replacementReaderPath = Join-Path $PSScriptRoot 'session/replacement.ps1'
    if (!(Test-Path -LiteralPath $replacementReaderPath -PathType Leaf)) { throw 'Missing EV6 replacement observation reader' }
    . $replacementReaderPath
    $reader = Get-Command Read-LiveReplacement -CommandType Function -ErrorAction Stop
    if ($reader.ScriptBlock.File -ne $replacementReaderPath) { throw 'Missing EV6 replacement observation function' }
    . "$PSScriptRoot/scenarios/rejoin.ps1"
    . "$PSScriptRoot/session/variants.ps1"
} else {
    . $planner
}
if ($modeIsProtocol) {
    $protocolEvidencePath = Join-Path $PSScriptRoot 'session/protocol.ps1'
    if (!(Test-Path -LiteralPath $protocolEvidencePath -PathType Leaf)) { throw 'Protocol evidence adapter is unavailable' }
    . $protocolEvidencePath
    . "$PSScriptRoot/session/protocol-run.ps1"
}

$startedAt = [DateTime]::UtcNow
$subject = 'experiences/movement/multiplayer'
if (!$PSBoundParameters.ContainsKey('RunLabel')) {
    if ($modeIsVariant) { $RunLabel = $Variant }
    elseif ($modeIsEarly) { $RunLabel = 'early-movement' }
    elseif ($modeIsProtocol) { $RunLabel = 'protocol' }
}
$runId = New-RunId $startedAt @($subject) $RunLabel
$paths = Get-RunPaths $subject
foreach ($directory in $paths.Values) {
    New-Item -ItemType Directory -Path $directory -ErrorAction Stop | Out-Null
}
$temp = Join-Path $paths.testing 'temp'
New-Item -ItemType Directory -Path $temp | Out-Null
$identity = [long]$startedAt.Ticks
$sourceIdentity = [ordered]@{
    commit=$pins.Commit; sha256=$pins.SourceSha256; scope='reviewed product inputs'
    hostOs=[Runtime.InteropServices.RuntimeInformation]::OSDescription
    target='x86_64-pc-windows-gnullvm'; features='client default and server only, separate builds'
}
$invocation = @('tools/live/session.ps1','-Mode',$Mode)
if ($modeIsVariant) { $invocation += @('-Variant',$Variant) }
if ($modeIsProtocol) { $invocation += @('-IncompatibleSha256',$IncompatibleSha256.ToUpperInvariant()) }
$receipt = New-RunReceipt $subject $invocation
$receipt.build.role = if ($modeIsVariant) { 'headless server, supervised worker, original and replacement graphical clients' }
    elseif ($modeIsProtocol) { 'headless server, supervised worker, two ordinary clients and one incompatible diagnostic client' }
    else { 'headless server, supervised worker, graphical clients A and B' }
$receipt.build.artifacts = $pins.ArtifactSha256
$receipt.required = @('artifacts')
$context = @{
    runId=$runId; paths=$paths; temp=$temp; identity=$identity
    processSeed=$identity; timeoutSeconds=$TimeoutSeconds; clock=[Diagnostics.Stopwatch]::StartNew()
    active=@{}; cursors=@{}; children=[Collections.Generic.List[object]]::new()
    workers=[Collections.Generic.List[object]]::new(); phases=[Collections.Generic.List[object]]::new()
    controls=[Collections.Generic.List[object]]::new(); hookEvents=[Collections.Generic.List[object]]::new()
    workerInterruption=$null; mode=$Mode
}
if ($modeIsProtocol) {
    $context.protocol = @{status='unavailable'; expectedImageSha256=$IncompatibleSha256.ToUpperInvariant()}
}
$failure = $null
$planDigest = $null
$variantCollection = $null
$stage = 'staging'
try {
    $staged = & (Join-Path $PSScriptRoot 'stage.ps1') -RunDirectory $paths.testing -GuestSha256 $pins.ArtifactSha256.module
    $context.images = @{client=$staged.Client; server=$staged.Server; worker=$staged.Worker}
    $context.artifacts = $pins.ArtifactSha256
    $stageIdentity = & {
        . $pinTool
        $observedStage = Get-LivePinStage $root $staged.Manifest ([ordered]@{
            client=$staged.Client; server=$staged.Server; worker=$staged.Worker
        })
        Assert-LiveProjectIdentity $observedStage.ProjectIdentity $pins.ProtocolSha256
        $observedStage
    }
    Assert-LiveSessionStage $pins $stageIdentity $context.images $root
    $manifestDigest = $stageIdentity.ManifestSha256
    $receipt.build.artifacts = $context.artifacts
    if ($modeIsProtocol) {
        $stage = 'protocol diagnostic pins'
        . "$PSScriptRoot/roles.ps1"
        $context.images.incompatible = (Get-LiveRolePaths).IncompatibleClient
        $context.artifacts = $pins.ArtifactSha256.Clone()
        $context.artifacts.incompatible = $context.protocol.expectedImageSha256
        if ($context.artifacts.incompatible -cin @($pins.ArtifactSha256.Values) -or
            (Get-FileHash -LiteralPath $context.images.incompatible).Hash -cne $context.artifacts.incompatible) {
            throw 'Protocol incompatible executable differs from its separate reviewed image pin'
        }
        $diagnosticProject = & {
            . $pinTool
            if (!(Get-Command Get-LiveProjectIdentity).Parameters.ContainsKey('Schema')) {
                throw 'Protocol schema 2 staged identity computation is unavailable'
            }
            Get-LiveProjectIdentity -MovementRoot $staged.MovementRoot -VerifiedFiles $stageIdentity.Files -Schema 2
        }
        if ($diagnosticProject.Schema -ne 2 -or $diagnosticProject.ProtocolSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
            $diagnosticProject.ProtocolSha256 -ceq $pins.ProtocolSha256) { throw 'Protocol schema 2 staged project identity differs' }
        $context.protocol.projectSha256 = $diagnosticProject.ProtocolSha256
        $receipt.build.artifacts = $context.artifacts
    }

    $stage = 'approved hook initialization'
    if ((Get-FileHash -LiteralPath $hooksPath).Hash -cne $pins.HookSha256) { throw 'Approved hook changed before initialization' }
    $context.hooks = & $hooksPath
    $hookNames = @('Prepare','Issue','Cleanup')
    if ($Mode -eq 'Full' -and @($scenario.Steps | Where-Object Action -CEQ 'Control').Count) { $hookNames += 'Control' }
    foreach ($name in $hookNames) {
        if ($context.hooks -isnot [Collections.IDictionary] -or $context.hooks[$name] -isnot [scriptblock]) {
            throw "Missing approved launcher hook: $name"
        }
    }
    $context.hookContext = @{
        serverProgram=$staged.Server; endpoint=$endpoint.ToString(); scratchDirectory=$paths.testing
        workingDirectory=$staged.MovementRoot; clock=$context.clock; timeoutSeconds=$TimeoutSeconds
    }
    $prepare = @{operation='Prepare';status='started';utc=[DateTime]::UtcNow.ToString('o')}
    $context.hookEvents.Add($prepare)
    try { $sessionDirectory = & $context.hooks.Prepare $context.hookContext }
    catch { $prepare.status = 'failed'; throw 'Approved session preparation failed' }
    finally { $prepare.finishedUtc = [DateTime]::UtcNow.ToString('o') }
    $prepare.status = 'returned'
    if ($sessionDirectory -isnot [string] -or ![IO.Path]::IsPathFullyQualified($sessionDirectory)) {
        $prepare.status = 'invalid-result'
        throw 'Approved preparation did not return one opaque directory path'
    }
    $context.hookContext.sessionDirectory = $sessionDirectory
    $prepare.status = 'directory-returned'

    $stage = 'host readiness'
    Start-LiveRole $context Host 1 @('--host','movement',$endpoint.ToString(),$sessionDirectory) $staged.MovementRoot
    Wait-LiveSignal $context 'host-ready' @{Kind='HostReady'; SourceRole='Host'}
    if ($Mode -eq 'Full') {
        $stage = 'blank smoke'
        $blank = @($scenario.BlankSteps)
        if ($blank.Count -ne 3 -or ($blank.Action -join '|') -cne 'Start|Wait|Stop' -or
            @($blank | Where-Object Role -CNE 'Blank').Count -or $blank[0].Attempt -ne 1 -or
            $blank[2].Attempt -ne 1 -or $blank[2].Mode -cne 'Clean' -or $blank[1].Signal -cne 'blank-menu-camera') {
            throw 'The frozen blank prerequisite needs its own client and clean stop'
        }
        Start-LiveRole $context Blank $blank[0].Attempt @() $staged.BlankRoot
        [ordered]@{runId=$runId;sessionId=$identity;process=$context.active.Blank.record.identity;pid=$context.active.Blank.record.pid;frameDirectory=$context.active.Blank.record.frameDirectory} |
            ConvertTo-Json | Set-Content -LiteralPath (Join-Path $paths.validation 'blank-process.json') -Encoding utf8
        Wait-LiveSignal $context $blank[1].Signal @{Kind='BlankMenuCamera'; SourceRole='Blank'}
        Stop-LiveRole $context Blank $blank[2].Mode
    }

    $stage = 'authority anchor'
    $anchorSource = Wait-LiveAnchorSource $context
    $anchorTick = [long]$anchorSource + [Math]::Max(300, [int]$scenario.MinimumAnchorLeadTicks)
    if ($modeIsVariant) {
        $stage = 'rejoin variant collection'
        $plan = New-LiveRejoinPlan -Registry $registry -ProofId $Variant -AnchorTick $anchorTick -ScratchDirectory $paths.testing
        $handlers = New-LiveRejoinLifecycle -Context $context -Plan $plan -ProofId $Variant `
            -RegistryFile $registryPath -RegistrySha256 $VariantRegistrySha256 `
            -StartOwned { param($ctx,$step,$role)
                Start-LiveSessionClient $ctx $role $step.Player $step.Attempt $step.Script $step.ScriptSha256
            } -ReadReplacement { param($sources,$step) Read-LiveReplacement -Sources $sources -Step $step }
        $planDigest = $context.rejoin.PlanSha256
        Invoke-LiveRejoinPlan -Plan $plan -Context $context -Lifecycle $handlers
    } else {
        $plan = New-LiveScenarioPlan -Scenario $scenario -Pins $pins -ScratchDirectory $paths.testing -AnchorTick $anchorTick
        if ($plan.AnchorTick -ne $anchorTick) { throw 'Scenario planner did not bind the observed anchor' }
        if ($usesEarlyPrefix) { $plan = Select-LiveEarlyMovementPlan $plan $scenario $paths.testing }
        if ($modeIsProtocol) { $plan = Select-LiveProtocolPlan $plan }
        $planDigest = Write-LiveMaterializedPlan $plan $paths.validation
        $roleAttempts = @{A=1; B=1; BClean=2; BCrash=3}
        if ($modeIsProtocol) { $roleAttempts.B = 2 }
        $startedRoles = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $stepNumber = 0
        foreach ($step in $plan.Steps) {
            $stepNumber++
            if ($stepNumber -le 2) {
                if ($step.Role -cne 'Host' -or ($stepNumber -eq 1 -and $step.Action -cne 'Start') -or
                    ($stepNumber -eq 2 -and ($step.Action -cne 'Wait' -or $step.Signal -cne 'host-ready'))) {
                    throw 'Materialized sequence does not begin host-first'
                }
                continue
            }
            $stage = "scenario step $stepNumber"
            Assert-LiveTime $context
            $role = $step.Role
            switch -CaseSensitive ($step.Action) {
                ProbeProtocol {
                    if (!$modeIsProtocol -or $role -cne 'Incompatible' -or $step.Attempt -ne 1) { throw 'Unexpected protocol diagnostic step' }
                    Invoke-LiveProtocolProbe $context $plan.Signals['b-first-join'].ByTick
                }
                Start {
                    if (!$roleAttempts.ContainsKey($role) -or [int]$step.Attempt -ne $roleAttempts[$role] -or
                        !$startedRoles.Add($role)) { throw 'Unexpected role or repeated attempt' }
                    if ($role -ceq 'A') {
                        $current = Get-LiveHostTick $context
                        if ($null -eq $current -or $current -ge $anchorTick) { throw 'Anchor expired before A could start' }
                    } elseif (!@($context.phases | Where-Object { $_.signal -ceq $plan.BeforeB -and $_.role -ceq 'A' }).Count) {
                        throw 'B is waiting for the observed A movement checkpoint'
                    }
                    if ($modeIsProtocol -and $role -ceq 'B' -and $context.protocol.status -cne 'observed-pending-comparison') {
                        throw 'Protocol diagnostic barrier must precede ordinary B'
                    }
                    if ($role -cne 'A' -and @($context.active.Keys | Where-Object { $_ -cin @('B','BClean','BCrash') }).Count) {
                        throw 'Prior B attempt is still running'
                    }
                    if ($role -ceq 'BCrash' -and !@($context.phases | Where-Object {
                        $_.signal -ceq 'b-crash-away' -and $_.peerRetirement.role -ceq 'BClean' -and $_.peerRetirement.attempt -eq 2
                    }).Count) { throw 'Peer retirement and the away checkpoint must precede the next B attempt' }
                    $player = if ($role -ceq 'A') { 'A' } else { 'B' }
                    Start-LiveSessionClient $context $role $player $step.Attempt $step.Script $step.ScriptSha256
                }
                Wait {
                    if ($step.Signal -cnotin $plan.Signals.Keys) { throw 'Scenario wait selector is missing' }
                    if ($step.Signal -ceq 'b-crash-away' -and $plan.Signals[$step.Signal].Kind -cne 'ConfirmedTickAfterPeerExpiry') {
                        throw 'Peer retirement prerequisite is missing from the crash-away selector'
                    }
                    Wait-LiveSignal $context $step.Signal $plan.Signals[$step.Signal]
                    if ($usesEarlyPrefix -and $step.Signal -ceq 'a-exit') {
                        $null = Read-LiveEarlyClientSample $context 'a-exit' $plan.Expected['a-exit']
                    }
                    if ($modeIsProtocol -and $step.Signal -ceq 'b-first-join') {
                        $baselineTick = $context.phases[-1].tick
                        if ($baselineTick -lt $context.protocol.after.tick) { throw 'Protocol B baseline precedes the post-refusal A sample' }
                        if ($baselineTick -gt $context.protocol.after.tick) {
                            Wait-LiveSignal $context 'protocol-a-at-b-baseline' @{SourceRole='A';Kind='ConfirmedTick';Tick=$baselineTick}
                        }
                    }
                }
                Control {
                    $limit = [long]$step.BeforeTick
                    $now = Get-LiveHostTick $context
                    if ($step.Provider -cne 'Daybreak' -or !$limit -or $null -eq $now -or $now -ge $limit) { throw 'Protected control provider or deadline is invalid' }
                    if ($step.Control -ceq 'worker-interrupted') { Start-LiveWorkerInterruptionObservation $context }
                    $proof = & $context.hooks.Control $context.hookContext $step.Control $limit
                    if ($proof.Control -cne $step.Control -or !$proof.EvidenceId -or
                        ($proof.Tick -isnot [long] -and $proof.Tick -isnot [int]) -or $proof.Tick -lt $now -or $proof.Tick -ge $limit) {
                        throw 'Approved protected control did not supply timely observed proof'
                    }
                    $hostRecord = $context.active.Host.record
                    $controlEvidence = Confirm-LivePublicControlReceipt $context $hostRecord $step $proof $now
                    $context.controls.Add($controlEvidence)
                    if ($step.Control -ceq 'worker-interrupted') {
                        $context.workerInterruption.controlTick = $proof.Tick
                        $context.workerInterruption.evidenceId = $proof.EvidenceId
                    }
                }
                Stop {
                    if ($step.Mode -cnotin @('Clean','Crash') -or ($role -ceq 'Host' -and
                        ($step.Mode -cne 'Clean' -or $context.active.Count -ne 1))) { throw 'Invalid stop ordering' }
                    if ($role -cne 'Host' -and (!$context.active.ContainsKey($role) -or
                        $context.active[$role].record.attempt -ne $step.Attempt)) { throw 'Wrong active client attempt to stop' }
                    if ($step.BeforeTick) {
                        $now = Get-LiveHostTick $context
                        if ($null -eq $now -or $now -ge $step.BeforeTick) { throw 'Client stop deadline elapsed' }
                    }
                    $stopping = $context.active[$role].record
                    Stop-LiveRole $context $role $step.Mode $step.BeforeTick
                    if ($step.BeforeTick) {
                        $now = Get-LiveHostTick $context
                        if ($null -eq $now -or $now -ge $step.BeforeTick) { throw 'Client stop exceeded its planned tick' }
                        if ($step.Mode -ceq 'Crash') { $stopping.crashObservedTick = $now }
                    }
                }
                default { throw 'Unknown materialized action' }
            }
        }
        $expectedRoleCount = if ($usesEarlyPrefix) { 2 } else { 4 }
        if ($startedRoles.Count -ne $expectedRoleCount) { throw 'Incomplete session role inventory' }
    }
    if ($context.active.Count -or !$context.workers.Count -or
        !(Test-Path -LiteralPath (Join-Path $paths.logs 'worker.log') -PathType Leaf)) { throw 'Incomplete session role or worker evidence' }
    $stage = 'native stop and trace evidence'
    foreach ($child in $context.children) {
        if ($child.record.role -ceq 'Host') {
            $child.record.authorityEvidence = Confirm-LiveAuthorityEvidence $context $child.record
        } elseif ($child.record.role -cne 'Incompatible') {
            $child.record.visual = Get-LiveVisualEvidence $context $child
            $requiredFrame = if ($child.record.role -ceq 'Blank') { 'blank.png' } else { 'movement.png' }
            if ($requiredFrame -cnotin $child.record.visual.frames.name) {
                throw "Missing joined framebuffer readback for $($child.record.role)"
            }
        }
        if (!(Test-Path -LiteralPath (Join-Path $paths.logs $child.record.trace) -PathType Leaf)) {
            throw "Missing recorder output for $($child.record.role)"
        }
    }
    if ($usesEarlyPrefix) {
        $stage = 'early movement evidence'
        $context.earlyMovement = Confirm-LiveEarlyMovement $context $plan
    }
    if ($modeIsProtocol) {
        $stage = 'protocol evidence comparison'
        if ((Get-FileHash -LiteralPath (Join-Path $paths.validation 'protocol-refusal.json')).Hash -cne $context.protocol.refusalSha256) {
            throw 'Protocol public refusal receipt changed during collection'
        }
        $context.protocol.comparison = Confirm-LiveProtocolEvidence -Context $context -Refusal $context.protocol.refusal `
            -CompatibleSha256 $pins.ProtocolSha256 -IncompatibleSha256 $context.protocol.projectSha256
        if (!$context.protocol.comparison) { throw 'Protocol evidence comparison returned no result' }
        $context.protocol.status = 'compared'
    }
    $stage = 'session input recheck'
    if ((Get-FileHash -LiteralPath $staged.Manifest).Hash -cne $manifestDigest -or
        (Get-FileHash -LiteralPath $scenarioPath).Hash -cne $scenarioDigest -or
        (Get-FileHash -LiteralPath $pinsPath).Hash -cne $pinsDigest -or
        (Get-FileHash -LiteralPath (Join-Path $paths.validation 'materialized-plan.json')).Hash -cne $planDigest) {
        throw 'Session inputs changed during collection'
    }
    if ($modeIsVariant -and (Get-FileHash -LiteralPath $registryPath).Hash -cne $VariantRegistrySha256) {
        throw 'Variant registry changed during collection'
    }
    if ($modeIsProtocol -and (Get-FileHash -LiteralPath $context.images.incompatible).Hash -cne $context.artifacts.incompatible) {
        throw 'Protocol diagnostic image changed during collection'
    }
    foreach ($step in $plan.Steps) {
        if ($step.Action -ceq 'Start' -and $step.Script -and
            (Get-FileHash -LiteralPath $step.Script).Hash -cne $step.ScriptSha256) {
            throw 'A materialized client input changed during collection'
        }
    }
    foreach ($input in $stageIdentity.Files) {
        if ((Get-FileHash -LiteralPath (Join-Path $staged.StageDirectory $input.Path)).Hash -cne $input.Sha256) {
            throw 'A staged input changed during collection'
        }
    }
    & $pinTool -VerifySource -Commit $pins.Commit -ExpectedSourceSha256 $pins.SourceSha256
} catch {
    $failure = "Session stopped at $stage"
    if ($_.Exception.Message -match '^(Missing observed phase|[A-Z] exited early|Session deadline|Missing recorder output|Missing approved launcher hook|Observation passed|Missing joined framebuffer|Authority capture|Host requested|Blank local exit|Peer retirement|Variant |Replacement |Early movement |Protocol |Control evidence )') {
        $failure = $_.Exception.Message
    }
} finally {
    $cleanupErrors = @()
    try { Find-LiveWorker $context }
    catch { $cleanupErrors += 'Could not verify the current worker during teardown' }
    $cleanupErrors += @(Close-LiveProcesses $context)
    if ($prepare -and $context.hookContext -and $context.hooks.Cleanup -is [scriptblock]) {
        $cleanup = @{operation='Cleanup';status='started';utc=[DateTime]::UtcNow.ToString('o')}
        $context.hookEvents.Add($cleanup)
        try {
            $null = & $context.hooks.Cleanup $context.hookContext
            $cleanup.status = 'returned'
        } catch {
            $cleanup.status = 'failed'
            $cleanupErrors += 'Approved connection cleanup did not complete'
        } finally { $cleanup.finishedUtc = [DateTime]::UtcNow.ToString('o') }
    }
    if ($cleanupErrors.Count) { $failure = (@($failure) + $cleanupErrors | Where-Object { $_ }) -join '; ' }
    if (!$failure) {
        try {
            if ($Mode -eq 'Full') {
                foreach ($control in $context.controls) {
                    $null = Read-LivePublicControlReceipt $paths.testing $control.evidenceId $control.requestOrdinal
                }
                Confirm-LiveWorkerInterruption $context
            } else { Confirm-LiveNormalWorkerShutdown $context }
        } catch {
            $failure = if ($_.Exception.Message -cmatch '^(Worker |Observed worker |Control evidence )') { $_.Exception.Message }
                else { 'Worker lifecycle was not bound to observed worker processes' }
        }
    }
    if ($context.rejoin) {
        try { $variantCollection = Write-LiveRejoinCollection $context (!$failure) }
        catch { $failure = (@($failure, 'Variant collection could not be finalized') | Where-Object { $_ }) -join '; ' }
    }
    $roleIdentities = [ordered]@{}
    foreach ($child in $context.children) {
        $roleIdentities[$child.record.role] = $child.record.identity
    }
    $roleIdentities.Worker = @($context.workers | ForEach-Object { $_.record.identity })
    $manifest = [ordered]@{
        hookEvents=$context.hookEvents.ToArray()
        roleIdentities=$roleIdentities
        schemaVersion=1; subject=$subject; mode=$Mode; runId=$runId; sessionId=$identity
        scope=switch ($Mode) { Full { 'windows-live' } EarlyMovement { 'windows-live-early-movement' } RejoinVariant { 'windows-live-rejoin-variant' } Protocol { 'windows-live-protocol' } }
        variant=if ($modeIsVariant) { $Variant }
        variantRegistrySha256=if ($modeIsVariant) { $VariantRegistrySha256 }
        variantCollection=if ($variantCollection) { 'rejoin-collection.json' }
        variantCollectionSha256=$variantCollection.Sha256
        earlyMovement=$context.earlyMovement
        protocol=$context.protocol
        artifacts=$pins.ArtifactSha256; stageManifestSha256=$manifestDigest; stageManifest='stage/stage.json'; protocolSha256=$pins.ProtocolSha256
        reviewedStageManifestSha256=$pins.StageManifestSha256; sourceSha256=$pins.SourceSha256; pinsSha256=$pinsDigest
        materializedPlanSha256=$planDigest; materializedPlan=if ($planDigest) { 'materialized-plan.json' }
        tickHz=60; scenarioSha256=$scenarioDigest; anchorSourceTick=$anchorSource; anchorTick=$anchorTick
        processes=@($context.children | ForEach-Object { $_.record })
        workers=@($context.workers | ForEach-Object { $_.record }); phases=$context.phases.ToArray(); controls=$context.controls.ToArray()
        workerInterruption=$context.workerInterruption
        observer='pending independent normalization and comparison'
    }
    $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $paths.validation 'launcher.json') -Encoding utf8
    $receipt.exitCode = if ($failure) { 1 } else { 0 }
    $receipt.result = if ($failure) { 'fail' } else { 'pass' }
    $receipt.mode = $Mode
    $receipt.evidenceLayer = switch ($Mode) { Full { 'launcher-collection' } EarlyMovement { 'early-movement-diagnostic' } RejoinVariant { 'rejoin-variant-collection' } Protocol { 'protocol-diagnostic' } }
    $receipt.liveAcceptance = if ($usesEarlyPrefix) { 'partial' } else { 'pending independent comparison' }
    $receipt.coverage = if ($modeIsEarly) { 'partial: A movement and B first baseline only' } elseif ($modeIsProtocol) {
        'partial: protocol diagnostic'
    } elseif ($modeIsVariant) { $Variant } else { 'full scenario collection' }
    $receipt.variantCollection = $manifest.variantCollection
    $receipt.variantCollectionSha256 = $manifest.variantCollectionSha256
    $receipt.variantRegistrySha256 = $manifest.variantRegistrySha256
    $receipt.launcher = 'launcher.json'
    $receipt.launcherSha256 = (Get-FileHash -LiteralPath (Join-Path $paths.validation $receipt.launcher)).Hash
    $receipt.sessionId = $identity
    $receipt.materializedPlan = $manifest.materializedPlan
    $receipt.materializedPlanSha256 = $planDigest
    if ($failure) { $receipt.error = $failure }
    Write-RunReceipt $paths $receipt
}
if ($failure) { throw $failure }
Get-Item -LiteralPath (Join-Path $paths.validation 'launcher.json')
