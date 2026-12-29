function Select-LiveProtocolPlan($Plan) {
    # Reuse the early plan while giving ordinary B its fresh issuance ordinal.
    $Plan.Mode = 'Protocol'
    $baseline = $Plan.Signals['b-first-join'].Clone()
    $baseline.Attempt = 2
    $Plan.Signals['b-first-join'] = $baseline
    $steps = foreach ($step in $Plan.Steps) {
        if ($step.Action -ceq 'Start' -and $step.Role -ceq 'B') {
            @{Action='ProbeProtocol'; Role='Incompatible'; Attempt=1}
            $step.Participant = 'B:2'
        }
        if ($step.Role -ceq 'B' -and $step.Action -cin @('Start','Stop')) { $step.Attempt = 2 }
        $step
    }
    $Plan.Steps = @($steps)
    $Plan
}

function Assert-LiveProtocolRefusalBinding($Context, $Refusal, $Candidate, [long] $Deadline) {
    $hostRecord = $Context.active.Host.record
    if ($Refusal.schemaVersion -ne 1 -or $Refusal.runId -cne $Context.runId -or $Refusal.sessionId -ne $Context.identity -or
        $Refusal.hostProcess -ne $hostRecord.identity -or $Refusal.clientProcess -ne $Candidate.identity -or
        $Refusal.attempt -ne $Candidate.attempt -or $Refusal.reason -cne 'protocol-mismatch' -or
        $Refusal.evidenceId -cnotmatch '\A[a-zA-Z0-9][a-zA-Z0-9_-]{0,95}\z' -or
        ($Refusal.sequence -isnot [int] -and $Refusal.sequence -isnot [long]) -or $Refusal.sequence -le 0 -or
        ($Refusal.tick -isnot [int] -and $Refusal.tick -isnot [long]) -or
        $Refusal.tick -le $Context.protocol.before.tick -or $Refusal.tick -ge $Deadline) {
        throw 'Protocol refusal receipt does not match this observed candidate and host window'
    }
}

function Write-LiveProtocolAttemptAndRequestRefusal($Context, $Locator, [long] $Deadline) {
    $remaining = [long][Math]::Floor(($Context.timeoutSeconds * 1000) - $Context.clock.Elapsed.TotalMilliseconds)
    if ($remaining -le 0) { throw 'Session deadline expired before the protocol refusal publisher' }

    $publicContext = [ordered]@{
        runId=[string]$Locator.runId
        sessionId=[long]$Locator.sessionId
        hostAuthorityPath=[IO.Path]::GetFullPath((Join-Path $Context.paths.logs $Context.active.Host.record.authority))
        validationDirectory=[IO.Path]::GetFullPath($Context.paths.validation)
        beforeTick=$Deadline
        remainingRunMilliseconds=$remaining
    }
    $event = @{
        operation='PublishProtocolRefusal'; role='Incompatible'; attempt=$Locator.attempt
        process=$Locator.clientProcess; status='started'; utc=[DateTime]::UtcNow.ToString('o')
    }
    $Locator | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $publicContext.validationDirectory 'protocol-attempt.json') -Encoding utf8
    $Context.hookEvents.Add($event)
    try {
        $null = & $Context.hooks.PublishProtocolRefusal $publicContext $Locator
        $event.status = 'returned'
    } catch {
        $event.status = 'failed'
        $event.failure = 'opaque-hook-threw'
        throw 'Protocol refusal publisher hook failed'
    } finally {
        $event.finishedUtc = [DateTime]::UtcNow.ToString('o')
    }
}

function Assert-LiveProtocolBStartWindow($Context, [long] $Deadline) {
    $Context.launchAttempt.substep = 'read-protocol-b-pre-issue-tick'
    $current = Get-LiveHostTick $Context
    if ($null -eq $current) {
        $Context.launchAttempt.reason = 'no-complete-authority-tick'
        throw 'Protocol B pre-Issue authority observation is unavailable'
    }
    $Context.launchAttempt.authorityTick = $current
    $Context.launchAttempt.substep = 'verify-protocol-b-baseline-deadline'
    if ($current -gt $Deadline) {
        $Context.launchAttempt.reason = 'protocol-b-baseline-deadline-passed'
        throw 'Protocol B baseline deadline passed before Issue'
    }
}

function Save-LiveProtocolCandidateExit($Context, $Candidate) {
    $errors = [Collections.Generic.List[string]]::new()
    Save-LiveProcessExit $Context $Candidate $errors
    if ($errors.Count) { throw "Protocol candidate exit evidence is incomplete: $($errors -join ', ')" }
}

function Invoke-LiveProtocolProbe($Context, [long] $Deadline) {
    $before = @($Context.phases | Where-Object signal -CEQ 'a-exit')
    if ($Context.protocol.status -cne 'unavailable' -or $Context.active.Count -ne 2 -or
        $before.Count -ne 1 -or !$before[0].epoch -or !$before[0].line -or
        $before[0].process -ne $Context.active.A.record.identity) {
        throw 'Protocol probe requires one observed A movement sample before ordinary B starts'
    }
    $Context.protocol.before = $before[0]
    Start-LiveSessionClient $Context 'Incompatible' 'B' 1
    $candidate = $Context.active.Incompatible
    $record = $candidate.record
    $Context.protocol.imageSha256 = (Get-FileHash -LiteralPath $Context.images.incompatible).Hash
    if ($Context.protocol.imageSha256 -cne $Context.protocol.expectedImageSha256) { throw 'Protocol diagnostic image changed at startup' }
    $Context.protocol.candidateProcess = $record.identity
    $locator = [ordered]@{
        schemaVersion=1; runId=[string]$Context.runId; sessionId=[long]$Context.identity
        hostProcess=[long]$Context.active.Host.record.identity
        clientProcess=[long]$record.identity; attempt=[int]$record.attempt; pid=[int]$record.pid
    }
    $view = $Context.Clone()
    $view.active = $Context.active.Clone()
    $view.active.Remove('Incompatible')
    Assert-LiveTime $view
    $beforePublishTick = Get-LiveHostTick $view
    if ($null -eq $beforePublishTick -or $beforePublishTick -ge $Deadline) {
        throw 'Protocol refusal observation unavailable before the ordinary B deadline'
    }
    Write-LiveProtocolAttemptAndRequestRefusal $Context $locator $Deadline

    $path = Join-Path $Context.paths.validation 'protocol-refusal.json'
    while (!$Context.protocol.refusal) {
        Assert-LiveTime $view
        $tick = Get-LiveHostTick $view
        if ($null -eq $tick -or $tick -ge $Deadline) { throw 'Protocol refusal observation unavailable before the ordinary B deadline' }
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            $bytes = [IO.File]::ReadAllBytes($path)
            $refusal = ConvertFrom-Json -InputObject ([Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]0xfeff)) -AsHashtable
            Assert-LiveProtocolRefusalBinding $Context $refusal $record $Deadline
            $Context.protocol.refusalSha256 = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
            $Context.protocol.refusal = [ordered]@{}
            foreach ($field in 'schemaVersion','runId','sessionId','hostProcess','clientProcess','attempt','sequence','tick','reason','evidenceId') {
                $Context.protocol.refusal[$field] = $refusal[$field]
            }
        } else {
            Start-Sleep -Milliseconds 50
        }
    }

    if ($candidate.process.HasExited) {
        # The producer receipt supplies the refusal. A spontaneous exit by itself
        # supplies only process termination evidence.
        $record.stop = 'observed-exit'
        Save-LiveProtocolCandidateExit $Context $candidate
        if (![Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]$candidate.pumps,5000)) { throw 'Protocol candidate logs did not drain' }
        $Context.active.Remove('Incompatible')
    } else {
        Stop-LiveRole $Context 'Incompatible' 'Clean' $Deadline
    }
    $current = Get-LiveHostTick $Context
    if ($null -eq $current) { throw 'Protocol host observation is unavailable after candidate exit' }
    $after = [Math]::Max([long]$current,[long]$Context.protocol.refusal.tick) + 6
    if ($after -ge $Deadline) { throw 'Protocol refusal left no observed A continuity window before ordinary B' }
    Wait-LiveSignal $Context 'protocol-host-after' @{SourceRole='Host';Kind='ConfirmedTick';Tick=$after}
    Wait-LiveSignal $Context 'protocol-a-after' @{SourceRole='A';Kind='ConfirmedTick';Tick=$after}
    $Context.protocol.after = $Context.phases[-1]
    $Context.protocol.status = 'observed-pending-comparison'
}
