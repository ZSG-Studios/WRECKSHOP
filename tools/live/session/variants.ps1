#Requires -Version 7.2

function New-LiveRejoinLifecycle {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable] $Context,
        [Parameter(Mandatory)][hashtable] $Plan,
        [Parameter(Mandatory)][string] $ProofId,
        [Parameter(Mandatory)][string] $RegistryFile,
        [Parameter(Mandatory)][ValidatePattern('\A[0-9A-F]{64}\z')][string] $RegistrySha256,
        [Parameter(Mandatory)][scriptblock] $StartOwned,
        [Parameter(Mandatory)][scriptblock] $ReadReplacement
    )
    if ($Context.rejoin -or !$Context.runId -or $Context.children.Count -ne 1 -or $Context.active.Count -ne 1 -or
        !$Context.active.Host -or $Context.active.Host.record.role -cne 'Host' -or
        $Context.active.Host.record.identity -ne $Context.children[0].record.identity -or
        $Context.active.Host.record.attempt -ne 1 -or $Context.active.Host.process.HasExited) {
        throw 'A variant needs its own fresh observed host and run'
    }
    if ($ProofId -cnotin @('crash-rejoin-inside-timeout','concurrent-same-player') -or
        $Plan.ProofId -cne $ProofId -or !$Plan.Steps -or $Plan.AnchorTick -le 0 -or $Plan.TimeoutSeconds -ne 10) {
        throw 'Variant plan differs from the selected proof'
    }
    $registryPath = (Resolve-Path -LiteralPath $RegistryFile).ProviderPath
    if ((Get-FileHash -LiteralPath $registryPath).Hash -cne $RegistrySha256) { throw 'Variant registry differs from the reviewed pin' }
    $Context.rejoin = @{
        ProofId=$ProofId; RunId=$Context.runId; AnchorTick=$Plan.AnchorTick; RegistrySha256=$RegistrySha256
        RegistryPath=$registryPath
        Host=$Context.active.Host; Children=@{}; StartedHost=$false; StartOwned=$StartOwned; ReadReplacement=$ReadReplacement
        Events=[Collections.Generic.List[object]]::new(); Lifecycle=[ordered]@{}; HostReplacement=$null
        PlanSha256=(Write-LiveMaterializedPlan $Plan $Context.paths.validation)
    }
    @{
        Start={ param($ctx,$step) Start-LiveRejoinStep $ctx $step }
        Wait={ param($ctx,$step) Wait-LiveRejoinStep $ctx $step }
        Stop={ param($ctx,$step) Stop-LiveRejoinStep $ctx $step }
    }
}

function Add-LiveRejoinEvent($State, [string] $Kind, [string] $Role, $Record, [string] $EvidenceId, $Fields) {
    $event = [ordered]@{
        Order=$State.Events.Count + 1; Kind=$Kind; Role=$Role; Attempt=$Record.attempt
        Process=$Record.identity; EvidenceId=$EvidenceId
    }
    foreach ($key in $Fields.Keys) { $event[$key] = $Fields[$key] }
    $State.Events.Add($event)
    $event
}

function Start-LiveRejoinStep($Context, $Step) {
    $state = $Context.rejoin
    if ($Step.Role -ceq 'Host') {
        if ($state.StartedHost) { throw 'Variant cannot adopt the host twice' }
        $state.StartedHost = $true
        $null = Add-LiveRejoinEvent $state 'Started' 'Host' $state.Host.record 'host-process' @{Pid=$state.Host.record.pid}
        return
    }
    $processRole = switch -CaseSensitive ($Step.Role) { BOriginal { 'B' } BReplacement { 'BClean' } }
    $attempt = if ($Step.Role -ceq 'BOriginal') { 1 } else { 2 }
    if (!$state.StartedHost -or !$processRole -or $Step.Attempt -ne $attempt -or $Step.Player -cne 'B' -or
        $Context.active.ContainsKey($processRole) -or $state.Children.ContainsKey($Step.Role) -or !$Step.Script -or
        $Step.ScriptSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or (Get-FileHash -LiteralPath $Step.Script).Hash -cne $Step.ScriptSha256) {
        throw 'Unexpected variant client start or input identity'
    }
    if ($Step.Role -ceq 'BOriginal') {
        $tick = Get-LiveHostTick $Context
        if ($null -eq $tick -or $tick -ge $state.AnchorTick) { throw 'Variant anchor expired before original start' }
    } else {
        $barrier = if ($state.ProofId -ceq 'crash-rejoin-inside-timeout') { 'observed-crash-exit' } else { 'observed-original-still-live' }
        if ($Step.After -cne $barrier -or $state.Events[-1].Signal -cne $barrier) {
            throw 'Replacement start lacks its observed original-process barrier'
        }
    }
    $null = & $state.StartOwned $Context $Step $processRole
    $child = $Context.active[$processRole]
    $record = $child.record
    if (!$record.identity -or !$record.pid -or !$record.startedAt -or $record.role -cne $processRole -or
        $record.attempt -ne $attempt -or @($Context.children | Where-Object { $_.record.identity -eq $record.identity }).Count -ne 1 -or
        $state.Host.record.identity -eq $record.identity -or $state.Children.BOriginal.record.identity -eq $record.identity) {
        throw 'Variant start did not register one fresh owned process for the role and attempt'
    }
    $state.Children[$Step.Role] = $child
    $prefix = if ($attempt -eq 1) { 'Original' } else { 'Replacement' }
    $event = Add-LiveRejoinEvent $state 'Started' $Step.Role $record 'process-start' @{Pid=$record.pid; StartedAt=$record.startedAt}
    $state.Lifecycle["${prefix}Process"] = $record.identity
    $state.Lifecycle["${prefix}StartOrder"] = $event.Order
}

function Add-LiveRejoinExit($State, [string] $Role, $Child, [string] $Kind) {
    if (!$Child.process.HasExited -or $null -eq $Child.process.ExitCode) { throw 'Variant exit requires an actual terminated process' }
    $record = $Child.record
    $record.exitedAt = $Child.process.ExitTime.ToUniversalTime().ToString('o')
    $record.exit = $Child.process.ExitCode
    $event = Add-LiveRejoinEvent $State 'Exited' $Role $record 'process-exit' @{
        ExitKind=$Kind; ExitCode=$record.exit; ExitedAt=$record.exitedAt
    }
    if ($Role -ceq 'BOriginal') {
        if ($State.Lifecycle.OriginalExitOrder) { throw 'Original variant exit was already recorded' }
        $State.Lifecycle.OriginalExitOrder = $event.Order
        $State.Lifecycle.OriginalExitKind = $Kind
    }
}

function Wait-LiveRejoinProcessState($Context, $Step) {
    $state = $Context.rejoin
    $old = $state.Children.BOriginal
    if ($Step.Role -cne 'BOriginal' -or !$old) { throw 'Variant lifecycle barrier requires the observed original process' }
    $running = !$old.process.HasExited
    switch -CaseSensitive ($Step.Signal) {
        'observed-crash-exit' {
            if ($state.ProofId -cne 'crash-rejoin-inside-timeout' -or $running -or
                $state.Lifecycle.OriginalExitKind -cne 'Crash' -or $old.record.stopDiagnostics.verdict -cne 'crash-exit') {
                throw 'Replacement requires the observed deliberate original crash'
            }
        }
        'observed-original-still-live' {
            if ($state.ProofId -cne 'concurrent-same-player' -or !$running -or
                $Context.active.B.record.identity -ne $old.record.identity) { throw 'Original is no longer live before replacement start' }
        }
        'original-stop-state' {
            if (!$state.HostReplacement -or $state.ProofId -cne 'concurrent-same-player') { throw 'Original cleanup lacks replacement proof' }
            if (!$running) {
                Add-LiveRejoinExit $state 'BOriginal' $old 'ObservedExit'
            } else {
                $Context.active.B = $old
            }
        }
        default { throw 'Unknown variant lifecycle barrier' }
    }
    Add-LiveRejoinEvent $state 'Barrier' 'BOriginal' $old.record 'process-state' @{
        Signal=$Step.Signal; State=if ($running) { 'Running' } else { 'Exited' }
    }
}

function Assert-LiveRejoinHostReplacement($State, $Observed, $Old, $New, $Step) {
    if ($Observed -isnot [Collections.IDictionary]) { throw 'Variant replacement producer returned an invalid record' }
    foreach ($field in 'OriginalEpoch','ReplacementEpoch','RetirementSequence','ActivationSequence',
        'RetiredAtNs','ActivatedAtNs','OldExpiryNs','ActivationTick') {
        $value = $Observed[$field]
        if (($value -isnot [int] -and $value -isnot [long]) -or $value -le 0) {
            throw "Variant replacement observation lacks a typed $field"
        }
    }
    if (!$Observed.EvidenceId -or !$Observed.Player -or $Observed.HostProcess -ne $State.Host.record.identity -or
        $Observed.OriginalProcess -ne $Old.identity -or $Observed.ReplacementProcess -ne $New.identity -or
        $Observed.OriginalEpoch -ne $Old.baselineEpoch -or $Observed.ReplacementEpoch -le $Observed.OriginalEpoch -or
        $Observed.Reason -cne 'replacement' -or $Observed.RetirementSequence -ge $Observed.ActivationSequence -or
        $Observed.ActivatedAtNs -lt $Observed.RetiredAtNs -or $Observed.ActivatedAtNs -ge $Observed.OldExpiryNs -or
        $Observed.ActivationTick -lt $State.OriginalHoldingTick -or $Observed.ActivationTick -gt $Step.ByTick) {
        throw 'Variant producer did not prove the matching old peer was replaced before timeout'
    }
}

function Wait-LiveRejoinReplacement($Context, $Step) {
    $state = $Context.rejoin
    $concurrent = $state.ProofId -ceq 'concurrent-same-player'
    $expected = if ($concurrent) { 'ConcurrentReplacement' } else { 'ReplacementInsideTimeout' }
    $old = $state.Children.BOriginal
    $new = $state.Children.BReplacement
    if ($state.HostReplacement -or $Step.Kind -cne $expected -or $Step.Role -cne 'Host' -or
        !$old.record.baselineEpoch -or !$new -or $Step.ByTick -le $state.OriginalHoldingTick) {
        throw 'Variant replacement selector or observed attempt differs'
    }

    # A replaced original may exit during this wait. Keep its owned handle and
    # prove overlap at the actual presentation before allowing subsequent waits.
    $view = $Context.Clone()
    $view.active = $Context.active.Clone()
    $view.active.Remove('B')
    $sources = [ordered]@{
        RunId=$Context.runId; SessionId=$Context.identity; LogDirectory=$Context.paths.logs
        HostProcess=$state.Host.record.identity; HostAuthority=$state.Host.record.authority
        OriginalProcess=$old.record.identity; OriginalEpoch=$old.record.baselineEpoch
        ReplacementProcess=$new.record.identity; ReplacementAttempt=$new.record.attempt
        ReplacementLog=$new.record.log; ReplacementTrace=$new.record.trace
    }
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while ($timer.Elapsed.TotalSeconds -lt 30) {
        Assert-LiveTime $view
        $observation = @(& $state.ReadReplacement $sources $Step)
        if ($observation.Count -gt 1) { throw 'Ambiguous variant replacement observation' }
        $presentation = if ($observation.Count) { $observation[0].Presentation }
        if ($presentation) {
            if (!$presentation.EvidenceId -or $presentation.Process -ne $new.record.identity -or
                $presentation.Attempt -ne $new.record.attempt) { throw 'Variant presentation does not match the replacement process' }
            if (!$state.Lifecycle.ReplacementAttemptOrder) {
                if ($concurrent -and $old.process.HasExited) { throw 'Variant replacement presentation lacked observed overlap' }
                $event = Add-LiveRejoinEvent $state 'Presented' 'BReplacement' $new.record $presentation.EvidenceId @{
                    OriginalWasLive=(!$old.process.HasExited)
                }
                if ($concurrent -and !$event.OriginalWasLive) { throw 'Original exited before the overlap observation' }
                $state.Lifecycle.ReplacementAttemptOrder = $event.Order
                $state.PresentationEvidenceId = $presentation.EvidenceId
            } elseif ($presentation.EvidenceId -cne $state.PresentationEvidenceId) {
                throw 'Variant replacement presentation changed during observation'
            }
        }
        $authority = if ($observation.Count) { $observation[0].Authority }
        if ($authority) {
            if (!$state.Lifecycle.ReplacementAttemptOrder) { throw 'Variant replacement activation lacks actual presentation evidence' }
            Assert-LiveRejoinHostReplacement $state $authority $old.record $new.record $Step
            $state.HostReplacement = [ordered]@{}
            foreach ($field in 'EvidenceId','HostProcess','OriginalProcess','ReplacementProcess','Player','OriginalEpoch',
                'ReplacementEpoch','RetirementSequence','ActivationSequence','RetiredAtNs','ActivatedAtNs','OldExpiryNs',
                'ActivationTick','Reason') {
                $state.HostReplacement[$field] = $authority[$field]
            }
            $state.ReplacementSources = $sources
            $state.ReplacementStep = $Step
            if ($concurrent) { $Context.active.Remove('B') }
            return Add-LiveRejoinEvent $state 'Barrier' 'Host' $state.Host.record $authority.EvidenceId @{
                Signal=$Step.Signal; Sequence=$authority.ActivationSequence; Tick=$authority.ActivationTick
            }
        }
        $tick = Get-LiveHostTick $view
        if ($null -ne $tick -and $tick -gt $Step.ByTick) { throw 'Variant replacement observation missed the host tick deadline' }
        Start-Sleep -Milliseconds 25
    }
    throw 'Variant replacement producer observation timed out'
}

function Wait-LiveRejoinTick($Context, $Step, [string] $ProcessRole) {
    $state = $Context.rejoin
    $record = $Context.active[$ProcessRole].record
    if (!$record) { throw 'Variant tick wait requires the observed active role' }
    if ($Step.Signal -ceq 'original-holds-after-entry') {
        Wait-LiveSignal $Context 'variant-original-first-baseline' @{
            SourceRole='B'; Kind='FirstBaseline'; ByTick=($Step.Tick - 1)
        }
    }

    $existing = @($Context.phases | Where-Object signal -CEQ $Step.Signal)
    if ($Step.Kind -ceq 'HostReady' -and $existing.Count -eq 1) {
        # The shared launcher observes readiness before it can choose an anchor.
        $phase = $existing[0]
    } else {
        $phaseCount = $Context.phases.Count
        Wait-LiveSignal $Context $Step.Signal @{
            SourceRole=$ProcessRole; Kind=$Step.Kind; Tick=$Step.Tick; ByTick=$Step.ByTick
        }
        if ($Context.phases.Count -ne $phaseCount + 1) { throw 'Variant wait did not collect one phase' }
        $phase = $Context.phases[-1]
    }
    if ($phase.signal -cne $Step.Signal -or
        !$phase.log -or !$phase.line -or $phase.process -ne $record.identity -or $phase.attempt -ne $record.attempt) {
        throw 'Variant tick observation does not match the process attempt'
    }
    if ($Step.Signal -ceq 'original-holds-after-entry') { $state.OriginalHoldingTick = $phase.tick }
    if ($Step.Signal -ceq 'replacement-first-baseline' -and
        (!$state.HostReplacement -or $phase.epoch -ne $state.HostReplacement.ReplacementEpoch -or
         $phase.tick -lt $state.HostReplacement.ActivationTick)) {
        throw 'Variant replacement baseline differs from the observed activation'
    }
    if ($Step.Signal -ceq 'single-generation-effect') {
        Wait-LiveSignal $Context 'variant-replacement-final-recipient' @{
            SourceRole='BClean'; Kind='ConfirmedTick'; Tick=$Step.Tick
        }
    }
    Add-LiveRejoinEvent $state 'Barrier' $Step.Role $record "$($phase.log):$($phase.line)" @{
        Signal=$Step.Signal; Tick=$phase.tick; Epoch=$phase.epoch
    }
}

function Confirm-LiveVariantAdmissions($Context, $Admissions) {
    Set-LiveSessionAdmissions $Context $Admissions @('B','BClean')
    $state = $Context.rejoin
    $old = Get-LiveObservedAdmission $Admissions $state.Children.BOriginal.record.baselineEpoch
    $new = Get-LiveObservedAdmission $Admissions $state.Children.BReplacement.record.baselineEpoch
    if (!$state.HostReplacement -or $old.player -ne $state.HostReplacement.Player -or
        $new.epoch -ne $state.HostReplacement.ReplacementEpoch -or $old.epoch -ne $state.HostReplacement.OriginalEpoch -or
        $old.peer -eq $new.peer -or $old.sequence -ge $new.sequence) {
        throw 'Variant host replacement differs from the completed admission binding'
    }
    $completed = @(& $state.ReadReplacement $state.ReplacementSources $state.ReplacementStep)
    if ($completed.Count -ne 1 -or $completed[0].Presentation.EvidenceId -cne $state.PresentationEvidenceId -or !$completed[0].Authority) {
        throw 'Variant replacement producer evidence is missing from the completed capture'
    }
    foreach ($field in $state.HostReplacement.Keys) {
        if ($state.HostReplacement[$field] -cne $completed[0].Authority[$field]) {
            throw 'Variant replacement producer evidence changed in the completed capture'
        }
    }
}

function Wait-LiveRejoinStep($Context, $Step) {
    switch -CaseSensitive ($Step.Kind) {
        Lifecycle { return Wait-LiveRejoinProcessState $Context $Step }
        ReplacementInsideTimeout { return Wait-LiveRejoinReplacement $Context $Step }
        ConcurrentReplacement { return Wait-LiveRejoinReplacement $Context $Step }
    }
    $processRole = switch -CaseSensitive ($Step.Role) { Host { 'Host' } BOriginal { 'B' } BReplacement { 'BClean' } }
    if (!$processRole -or $Step.Kind -cnotin @('HostReady','ConfirmedTick','FirstBaseline')) {
        throw 'Unknown variant tick or lifecycle selector'
    }
    Wait-LiveRejoinTick $Context $Step $processRole
}

function Stop-LiveRejoinStep($Context, $Step) {
    $state = $Context.rejoin
    $child = if ($Step.Role -ceq 'Host') { $state.Host } else { $state.Children[$Step.Role] }
    $processRole = $child.record.role
    if (!$processRole -or $Context.active[$processRole].record.identity -ne $child.record.identity -or
        $Step.Mode -cnotin @('Clean','Crash') -or
        ($Step.Role -ceq 'Host' -and ($Context.active.Count -ne 1 -or $Step.Mode -cne 'Clean')) -or
        ($Step.Mode -ceq 'Crash' -and ($Step.Role -cne 'BOriginal' -or
            $state.ProofId -cne 'crash-rejoin-inside-timeout' -or !$Step.BeforeTick))) {
        throw 'Unexpected variant stop or process attempt'
    }
    if ($Step.BeforeTick) {
        $tick = Get-LiveHostTick $Context
        if ($null -eq $tick -or $tick -ge $Step.BeforeTick) { throw 'Variant stop missed its host tick deadline' }
    }
    Stop-LiveRole $Context $processRole $Step.Mode $Step.BeforeTick
    Add-LiveRejoinExit $state $Step.Role $child $Step.Mode
    if ($Step.BeforeTick) {
        $tick = Get-LiveHostTick $Context
        if ($null -eq $tick -or $tick -ge $Step.BeforeTick) { throw 'Variant exit missed its host tick deadline' }
    }
}

function Write-LiveRejoinCollection($Context, [bool] $CollectionComplete) {
    $state = $Context.rejoin
    if (!$state) { throw 'No variant collection exists for this run' }
    $planPath = Join-Path $Context.paths.validation 'materialized-plan.json'
    if ($CollectionComplete -and ($Context.active.Count -or !$state.HostReplacement -or
        !$state.Lifecycle.OriginalExitOrder -or !$state.Lifecycle.ReplacementAttemptOrder -or
        $state.Events[-1].Kind -cne 'Exited' -or $state.Events[-1].Role -cne 'Host' -or
        (Get-FileHash -LiteralPath $state.RegistryPath).Hash -cne $state.RegistrySha256 -or
        (Get-FileHash -LiteralPath $planPath).Hash -cne $state.PlanSha256)) {
        throw 'Variant collection lacks matched completion evidence'
    }
    $record = [ordered]@{
        SchemaVersion=1; ProofId=$state.ProofId; RunId=$state.RunId; HostProcess=$state.Host.record.identity
        AnchorTick=$state.AnchorTick; RegistrySha256=$state.RegistrySha256; MaterializedPlan='materialized-plan.json'
        MaterializedPlanSha256=$state.PlanSha256; CollectionComplete=$CollectionComplete
        Lifecycle=$state.Lifecycle; Events=$state.Events.ToArray()
        HostReplacement=$state.HostReplacement; Phases=$Context.phases.ToArray()
        Processes=@($Context.children | ForEach-Object { $_.record })
    }
    $path = Join-Path $Context.paths.validation 'rejoin-collection.json'
    $bytes = [Text.Encoding]::UTF8.GetBytes(($record | ConvertTo-Json -Depth 14 -WarningAction Stop) + "`n")
    $writer = [IO.File]::Open($path, 'CreateNew', 'Write', 'Read')
    try { $writer.Write($bytes,0,$bytes.Length) }
    finally { $writer.Dispose() }
    [ordered]@{ Path=$path; Sha256=(Get-FileHash -LiteralPath $path).Hash }
}
