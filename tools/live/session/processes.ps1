function Set-LiveOrdinaryFullChildSelection {
 param([System.Collections.Generic.IDictionary[string,string]]$Environment,[Collections.IDictionary]$Context,[string]$Role,[int]$Attempt,[long]$AssignedCaptureIdentity)
 $field='WRECKSHOP_ORDINARY_FULL_SELECTION'
 # Never inherit or forward an unrelated original child's opt-in.
 [void]$Environment.Remove($field)
 if($Role -cne 'Host' -or !$Context.Contains('FullDisplayStartupData') -or !$Context.FullDisplayStartupData){return}
 $data=$Context.FullDisplayStartupData;$s=$data.Selection
 if($Context.mode -cne 'Full' -or $Attempt -ne 1 -or $data.Kind -cne 'SupervisedOrdinaryFull' -or $s.Mode -cne 'Full' -or $s.Run -ne $Context.identity -or $s.Session -ne $Context.identity -or $s.HostProcess -ne $AssignedCaptureIdentity -or $Environment['WRECKSHOP_LIVE_RUN_ID'] -cne [string]$s.Run -or $Environment['WRECKSHOP_LIVE_SESSION_ID'] -cne [string]$s.Session -or $Environment['WRECKSHOP_LIVE_PROCESS_ID'] -cne [string]$s.HostProcess){throw 'Actual original Host capture allocation differs from Full setup'}
 $wire=$data.NativeField|ConvertFrom-Json -AsHashtable
 if($wire.kind -cne 'SupervisedOrdinaryFull' -or $wire.run_label -cne $Context.runId -or $wire.run -ne $s.Run -or $wire.session -ne $s.Session -or $wire.host -ne $s.HostProcess -or $wire.scenario_sha256 -cne $s.ScenarioSha256){throw 'Native and launcher selection mirrors differ'}
 $Environment[$field]=[string]$data.NativeField
}




function Assert-LiveRoleStartDeadline($Context, $Launch) {
    if ($Context.clock.Elapsed.TotalSeconds -ge $Context.timeoutSeconds) {
        $Launch.substep = 'verify-session-deadline'
        $Launch.reason = 'session-deadline-expired'
        throw 'Session deadline expired'
    }
}

function Start-LiveRole($Context, [string] $Role, [int] $Attempt, [string[]] $Arguments, [string] $WorkingDirectory) {
    $timing = [ordered]@{entryMilliseconds=$Context.clock.ElapsedMilliseconds}
    $launch = @{role=$Role; attempt=$Attempt; substep='verify-role-image'; timing=$timing}
    $Context.launchAttempt = $launch
    $stem = switch ($Role) { Host { 'host' } Blank { 'blank-client' } A { 'client-a' } B { 'client-b' } BClean { 'client-b-2' } BCrash { 'client-b-3' } Incompatible { 'client-incompatible' } }
    $imageRole = switch ($Role) { Host { 'server' } Incompatible { 'incompatible' } default { 'client' } }
    $image = $Context.images[$imageRole]
    $timing.imageVerifyStartedMilliseconds = $Context.clock.ElapsedMilliseconds
    try {
        Assert-LiveRoleImageLease $Context $imageRole
    } finally {
        $timing.imageVerifyFinishedMilliseconds = $Context.clock.ElapsedMilliseconds
    }
    if ($Role -ceq 'Host') {
        $launch.substep = 'verify-adjacent-worker-image'
        $timing.workerImageVerifyStartedMilliseconds = $Context.clock.ElapsedMilliseconds
        try {
            if ((Get-FileHash -LiteralPath $Context.images.worker).Hash -cne $Context.artifacts.worker) {
                throw 'Adjacent worker changed before host launch'
            }
        } finally {
            $timing.workerImageVerifyFinishedMilliseconds = $Context.clock.ElapsedMilliseconds
        }
    }

    $launch.substep = 'prepare-process-start-info'
    $info = [Diagnostics.ProcessStartInfo]::new($image)
    $info.WorkingDirectory = $WorkingDirectory
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $Role -ceq 'Host'
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    foreach ($argument in $Arguments) { $info.ArgumentList.Add($argument) }
    [long]$identity = $Context.processSeed + $Context.children.Count + 1
    $trace = "$stem.trace.jsonl"
    $quitName = "$stem.quit"
    $quitPath = Join-Path $Context.paths.testing $quitName
    $launch.substep = 'verify-quit-marker-absent'
    if (Test-Path -LiteralPath $quitPath) { throw 'Quit marker must be absent before launch' }
    $launch.substep = 'prepare-process-environment'
    $frameControl = 'WRECKSHOP_FRAME_CONTROL'
    if ($Context['mode'] -cne 'EarlyMovement' -or $Role -cne 'A' -or $info.Environment[$frameControl] -cne '1') {
        [void]$info.Environment.Remove($frameControl)
    }
    $frameDirectory = $null
    $authority = $null
    $info.Environment['WRECKSHOP_LIVE_TRACE'] = Join-Path $Context.paths.logs $trace
    $info.Environment['WRECKSHOP_LIVE_RUN_ID'] = [string]$Context.identity
    $info.Environment['WRECKSHOP_LIVE_SESSION_ID'] = [string]$Context.identity
    $info.Environment['WRECKSHOP_LIVE_PROCESS_ID'] = [string]$identity
    [void]$info.Environment.Remove('WRECKSHOP_H11_SELECTION')
    if ($Context.H11StartupData) { Set-LiveH11ChildSelection $info.Environment $Context $Role $Attempt $identity }
    Set-LiveOrdinaryFullChildSelection $info.Environment $Context $Role $Attempt $identity
    Set-LiveContactDenialChildSelection $info.Environment $Context $Role $Attempt $identity
    if ($Role -ceq 'Host') {
        $info.Environment['WRECKSHOP_HOST_QUIT_FILE'] = $quitPath
        $authority = "$trace.authority.jsonl"
        $info.Environment['WRECKSHOP_WORKER_LOG'] = Join-Path $Context.paths.logs 'worker.log'
        $info.Environment['WRECKSHOP_LIVE_WORKER_SHA256'] = $Context.artifacts.worker
    } else {
        # UI4 resolves .data from the staged client cwd. The stage itself is
        # inside this run's testing root, so neither client writes primary data.
        $frames = Join-Path $WorkingDirectory ".data/frames-$stem"
        $launch.substep = 'prepare-frame-directory'
        $frameDirectory = Get-RunRelativePath $Context.paths.testing $frames
        if (Test-Path -LiteralPath $frames) { throw 'Frame directory must be new for this attempt' }
        [void][IO.Directory]::CreateDirectory($frames)
        $launch.substep = 'prepare-process-environment'
        $info.Environment['WRECKSHOP_CLIENT_QUIT_FILE'] = $quitPath
        $info.Environment['WRECKSHOP_PRESENTATION_TRACE'] = '1'
        $info.Environment['WRECKSHOP_FRAME_DIR'] = $frames
        $info.Environment['WRECKSHOP_CLIENT_CAPTURE'] = Join-Path $Context.paths.logs $trace
        $info.Environment['WRECKSHOP_CAPTURE_RUN_ID'] = [string]$Context.identity
        $info.Environment['WRECKSHOP_CAPTURE_SESSION_ID'] = [string]$Context.identity
        $info.Environment['WRECKSHOP_CAPTURE_PROCESS_ID'] = [string]$identity
    }
    $info.Environment['TEMP'] = $Context.temp
    $info.Environment['TMP'] = $Context.temp

    $record = [ordered]@{
        role=$Role; attempt=$Attempt; identity=$identity; pid=$null; startedAt=$null
        log="$stem.log"; stderr="$stem.stderr.log"; trace=$trace; authority=$authority; frameDirectory=$frameDirectory
        frameControlRequested=($info.Environment[$frameControl] -ceq '1')
        quitMarker=$quitName; quitRequestedAt=$null; exitedAt=$null; exit=$null; stop=$null; stopDiagnostics=$null
        baselineEpoch=$null; crashObservedTick=$null; launchTiming=$timing
    }
    if ($info.Environment.ContainsKey('WRECKSHOP_CONTACT_DENIAL_SELECTION')) {
        # Retain original allocation correlation through the ordinary child record.
        # This declares no observed lifetime, start, successful write or closure.
        $record['contactDenialScopeToken'] = $Context.ContactDenialStartupData.ScopeToken
        $record['contactDenialHostCapture'] = $Context.ContactDenialStartupData.Selection.HostProcess
    }
    # Declare only a fresh optional destination. The Host creates it lazily.
    if ($Role -ceq 'Host' -and $info.Environment['WRECKSHOP_LIVE_UPDATE_TIMING'] -ceq '1') {
        $bootName = "$trace.boot.jsonl"
        try {
            if (!(Test-Path -LiteralPath (Join-Path $Context.paths.logs $bootName) -ErrorAction Stop)) {
                $record['bootTiming'] = $bootName
            }
        } catch {
            # No freshness observation means no declaration or evidence credit.
        }
    }
    $streams = [Collections.Generic.List[object]]::new()
    try {
        foreach ($name in $record.log, $record.stderr) {
            $launch.substep = if ($name -ceq $record.log) { 'create-stdout-log' } else { 'create-stderr-log' }
            $streams.Add([IO.FileStream]::new((Join-Path $Context.paths.logs $name),
                [IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::Read,1))
        }
        Assert-LiveRoleStartDeadline $Context $launch
        $launch.substep = 'start-native-process'
        $timing.nativeStartStartedMilliseconds = $Context.clock.ElapsedMilliseconds
        try { $process = [Diagnostics.Process]::Start($info) }
        finally { $timing.nativeStartFinishedMilliseconds = $Context.clock.ElapsedMilliseconds }
    } catch {
        foreach ($stream in $streams) {
            try { $stream.Dispose() }
            catch { $launch.logDisposalFailed = $true }
        }
        throw
    }
    $child = @{ process=$process; record=$record; streams=$streams; pumps=@(); cursors=@() }
    [void](Add-LiveContactSupervisorObservedEdge $Context 'Start' $child)
    $Context.children.Add($child)
    $Context.active[$Role] = $child
    $launch.substep = 'record-process-identity'
    $record.pid = $process.Id
    $record.startedAt = $process.StartTime.ToUniversalTime().ToString('o')
    $timing.identityObservedMilliseconds = $Context.clock.ElapsedMilliseconds
    $launch.substep = 'start-stdout-pump'
    $originalStdout = $process.StandardOutput.BaseStream
    $child.pumps += $originalStdout.CopyToAsync($streams[0])
    $launch.substep = 'start-stderr-pump'
    $originalStderr = $process.StandardError.BaseStream
    $child.pumps += $originalStderr.CopyToAsync($streams[1])
    if ((Test-LiveInnerSelected $Context) -and $Role -cin @('Host','A','B')) {
        $child['contactDenialSourcePair'] = @($originalStdout,$originalStderr)
        [void](Save-LiveContactDenialInnerAcquisition $Context $child)
        [void](Add-LiveContactSupervisorObservedEdge $Context 'Acquire' $child)
    }
    $Context.launchAttempt = $null
}

function Find-LiveWorker($Context) {
    if (!$Context.active.ContainsKey('Host') -or $Context.active.Host.process.HasExited) { return }
    $hostId = $Context.active.Host.process.Id
    $matches = @(Get-CimInstance Win32_Process -Filter "ParentProcessId = $hostId AND Name = 'wreckshop-worker.exe'" |
        Where-Object { $_.ExecutablePath -and [IO.Path]::GetFullPath($_.ExecutablePath) -ieq $Context.images.worker })
    if ($matches.Count -gt 1) { throw 'Multiple live workers match the host' }
    if (!$matches.Count) { return }
    $match = $matches[0]
    $existing = $Context.workers | Where-Object {
        $_.record.pid -eq $match.ProcessId -and $_.record.startedAt -eq $match.CreationDate.ToUniversalTime().ToString('o')
    }
    if ($existing) { return }
    try { $process = [Diagnostics.Process]::GetProcessById($match.ProcessId) }
    catch [ArgumentException] { return }
    try {
        $started = $process.StartTime.ToUniversalTime()
        if ($process.HasExited -or $started -lt $Context.active.Host.process.StartTime.ToUniversalTime() -or
            [Math]::Abs(($started - $match.CreationDate.ToUniversalTime()).TotalMilliseconds) -ge 1) { return }
        # Keep the matched live process handle until teardown reads its exit metadata.
        try {
            $handle = $process.SafeHandle
            if (!$handle -or $handle.IsInvalid -or $handle.IsClosed) { throw 'Worker process handle is unavailable' }
        }
        catch {
            if ($process.HasExited) { return }
            throw 'Could not retain the observed worker process handle'
        }
        $Context.workers.Add(@{process=$process; record=[ordered]@{
            role='Worker'; pid=$process.Id; startedAt=$match.CreationDate.ToUniversalTime().ToString('o'); hostPid=$hostId
            identity=$Context.processSeed + 100 + $Context.workers.Count; log='worker.log'; exitedAt=$null; exit=$null; stop=$null
        }})
        $process = $null
    } finally { if ($process) { $process.Dispose() } }
}

# Only fixed launcher messages may cross the public role failure boundary.
function Test-LiveRoleFailureMessage([string] $Message) {
    if ($Message -cnotmatch '\A(?:Host|Blank|A|B|BClean|BCrash|Incompatible) (.+)\z') { return $false }
    $reason = $Matches[1]
    if ($reason -cmatch '\Aexited early with code (-?[0-9]{1,10})\z') {
        $code = 0
        return [int]::TryParse($Matches[1], [ref]$code)
    }
    return $reason -cin @(
        'log capture failed', 'has no active attempt', 'exited before the requested Clean', 'exited before the requested Crash',
        'quit marker appeared before the stop request', 'needs an independently observed baseline before clean leave',
        'stop deadline elapsed before pixel evidence',
        'did not stop within its deadline', 'stop logs did not drain', 'did not produce a distinct crash exit',
        'did not finish its ordinary stop', 'local exit diagnostic missing or ambiguous',
        'leave request does not match the observed epoch', 'disconnect did not follow the matching leave request'
    )
}

function Set-LiveLaunchFailureKind($Launch, [Exception] $Exception) {
    if ($Launch.substep -ceq 'approved-issue-hook') {
        $Launch.kind = 'opaque-hook-threw'
        return
    }
    $Launch.kind = 'local-start-failure'
    for ($cause = $Exception; $cause; $cause = $cause.InnerException) {
        if ($cause -is [ComponentModel.Win32Exception]) {
            $Launch.kind = 'native-os-error'
            $Launch.osErrorCode = $cause.NativeErrorCode
            return
        }
        if ($cause -is [UnauthorizedAccessException]) {
            $Launch.kind = 'access-denied'
            return
        }
        if ($cause -is [IO.IOException]) {
            $Launch.kind = 'filesystem-io-error'
            return
        }
    }
}

function Start-LiveWorkerInterruptionObservation($Context) {
    if ($Context.workerInterruption) { throw 'Worker interruption was already observed' }
    Find-LiveWorker $Context
    $hostRecord = $Context.active.Host.record
    $workers = @($Context.workers | Where-Object { $_.record.hostPid -eq $hostRecord.pid -and !$_.process.HasExited })
    if ($workers.Count -ne 1) { throw 'Worker interruption needs one observed current host child' }
    $record = $workers[0].record
    $Context.workerInterruption = [ordered]@{
        hostProcess=$hostRecord.identity; process=$record.identity; pid=$record.pid
        controlStartedUtc=[DateTime]::UtcNow.ToString('o'); controlTick=$null; evidenceId=$null
        capture='pending independent interrupted-worker evidence'
    }
}

function Stop-LiveRole($Context, [string] $Role, [string] $Mode, [long] $BeforeTick = 0) {
    $child = $Context.active[$Role]
    if (!$child) { throw "$Role has no active attempt" }
    $process = $child.process
    if ($process.HasExited) { throw "$Role exited before the requested $Mode" }
    $child.record.stop = $Mode
    $marker = Join-Path $Context.paths.testing $child.record.quitMarker
    if (Test-Path -LiteralPath $marker) { throw "$Role quit marker appeared before the stop request" }
    if ($Mode -ceq 'Crash') {
        $process.Kill($true)
    } else {
        if ($Role -ceq 'Incompatible' -and !$Context.protocol.refusal) { throw 'Protocol candidate clean stop lacks an observed refusal receipt' }
        if ($Role -cnotin @('Host','Blank','Incompatible') -and $null -eq $child.record.baselineEpoch) {
            throw "$Role needs an independently observed baseline before clean leave"
        }
        if ($Role -cnotin @('Host','Incompatible')) {
            $expectedFrame = if ($Role -ceq 'Blank') { 'blank.png' } else { 'movement.png' }
            $visualClock = [Diagnostics.Stopwatch]::StartNew()
            do {
                Assert-LiveTime $Context
                if ($BeforeTick) {
                    $tick = Get-LiveHostTick $Context
                    if ($null -eq $tick -or $tick -ge $BeforeTick) { throw "$Role stop deadline elapsed before pixel evidence" }
                }
                $visual = Get-LiveVisualEvidence $Context $child
                if ($expectedFrame -cin $visual.frames.name) { break }
                Start-Sleep -Milliseconds 100
            } while ($visualClock.Elapsed.TotalSeconds -lt 5)
            if ($expectedFrame -cnotin $visual.frames.name) { throw "Missing joined framebuffer readback for $Role before stop" }
        }
        [IO.File]::Open($marker,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::Read).Dispose()
        $child.record.quitRequestedAt = [DateTime]::UtcNow.ToString('o')
    }
    $seconds = [Math]::Max(0, [Math]::Min(10, $Context.timeoutSeconds - $Context.clock.Elapsed.TotalSeconds))
    try { $nativeTerminalObserved = $process.WaitForExit([int]($seconds * 1000)) }
    catch { Set-LiveContactSupervisorUnavailable $Context; Set-LiveInnerObservationUnknown $Context 'existing-terminal-wait-failed' $child; throw }
    if (!$nativeTerminalObserved) { Set-LiveContactSupervisorUnavailable $Context; Set-LiveInnerObservationUnknown $Context 'existing-terminal-wait-incomplete' $child; throw "$Role did not stop within its deadline" }
    $exitErrors = [Collections.Generic.List[string]]::new()
    Save-LiveProcessExit $Context $child $exitErrors
    if ($exitErrors.Count) { Set-LiveContactSupervisorUnavailable $Context; Set-LiveInnerObservationUnknown $Context 'existing-exit-observation-failed' $child; throw ($exitErrors -join ', ') }
    [void](Add-LiveContactSupervisorObservedEdge $Context 'Terminal' $child $nativeTerminalObserved)
    try { $originalDrainObserved = [Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]$child.pumps, 5000) }
    catch { Set-LiveContactSupervisorUnavailable $Context; Set-LiveInnerObservationUnknown $Context 'existing-drain-failed' $child; throw }
    if (!$originalDrainObserved) { Set-LiveContactSupervisorUnavailable $Context; Set-LiveInnerObservationUnknown $Context 'existing-drain-incomplete' $child; throw "$Role stop logs did not drain" }
    [void](Add-LiveContactSupervisorObservedEdge $Context 'Drain' $child $nativeTerminalObserved $originalDrainObserved)
    [void](Save-LiveContactDenialInnerTerminalDrain $Context $child $nativeTerminalObserved $originalDrainObserved)
    $stdout = @(Get-Content -LiteralPath (Join-Path $Context.paths.logs $child.record.log) |
        Where-Object { $_ -cmatch '^(?:host_stop|client_leave) ' })
    $stderr = @(Get-Content -LiteralPath (Join-Path $Context.paths.logs $child.record.stderr) |
        Where-Object { $_ -cmatch '^(?:host stop |client_leave phase=failed)' })
    $child.record.stopDiagnostics = Confirm-LiveStopTrace $Role $Mode $child.record.baselineEpoch $child.record.exit $stdout $stderr
    if ($Mode -ceq 'Clean') { $child.record.cleanTerminalObservedMilliseconds = $Context.clock.ElapsedMilliseconds }
    $Context.active.Remove($Role)
}

# Report only observed release. The original owner still verifies and closes the images.
function Complete-LiveRoleTeardown($Context) {
    try {
        $failures = @(Close-LiveProcessesAndImages $Context)
    } catch {
        if ($Context.imageVerification) { $Context.imageVerification.released = $false }
        return 'Process or image finalization did not complete'
    }
    if ($Context.imageVerification -and ($failures -cmatch '^Reviewed image lease disposal failed for ')) {
        $Context.imageVerification.released = $false
    }
    $failures
}

function Close-LiveProcesses($Context) {
    $errors = [Collections.Generic.List[string]]::new()
    $children = $Context.children.ToArray()
    [Array]::Reverse($children)
    foreach ($child in $children) {
        $process = $child.process
        try {
            $nativeTerminalObserved = $process.HasExited
            if (!$nativeTerminalObserved) {
                $child.record.stop = 'emergency'
                $process.Kill($true)
                $nativeTerminalObserved = $process.WaitForExit(10000)
                if (!$nativeTerminalObserved) { throw 'Owned process did not stop' }
            }
            $previousExitErrors = $errors.Count
            Save-LiveProcessExit $Context $child $errors
            if ($errors.Count -ne $previousExitErrors) { Set-LiveContactSupervisorUnavailable $Context; Set-LiveInnerObservationUnknown $Context 'existing-exit-observation-failed' $child }
            [void](Add-LiveContactSupervisorObservedEdge $Context 'Terminal' $child $nativeTerminalObserved)
            $originalDrainObserved = $null
            if ($child.pumps.Count) {
                $originalDrainObserved = [Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]$child.pumps, 5000)
                if (!$originalDrainObserved) { throw 'Role logs did not drain' }
            }
    [void](Add-LiveContactSupervisorObservedEdge $Context 'Drain' $child $nativeTerminalObserved $originalDrainObserved)
    [void](Save-LiveContactDenialInnerTerminalDrain $Context $child $nativeTerminalObserved $originalDrainObserved)
        } catch { Set-LiveContactSupervisorUnavailable $Context; Set-LiveInnerObservationUnknown $Context 'existing-role-finalization-failed' $child; $errors.Add("Could not finalize $($child.record.role) process or logs") }
        finally {
            $priorErrors = $errors.Count
            foreach ($cursor in $child.cursors) {
                try { $cursor.reader.Dispose() }
                catch { $errors.Add("Could not dispose $($child.record.role) log reader") }
            }
            foreach ($stream in $child.streams) {
                try { $stream.Dispose() }
                catch { $errors.Add("Could not dispose $($child.record.role) log stream") }
            }
            try { $process.Dispose() }
            catch { $errors.Add("Could not dispose $($child.record.role) process") }
            if ($errors.Count -eq $priorErrors) {
                [void](Save-LiveContactDenialInnerCleanup $Context $child)
                [void](Add-LiveContactSupervisorObservedEdge $Context 'Cleanup' $child)
            } else {
                Set-LiveContactSupervisorUnavailable $Context
                Set-LiveInnerObservationUnknown $Context 'existing-role-finalization-failed' $child
            }
        }
    }
    foreach ($worker in $Context.workers) {
        $substep = 'check-process-exit'
        try {
            if (!$worker.process.HasExited) {
                $errors.Add('The host left a live worker after shutdown')
                $worker.record.stop = 'emergency'
                $substep = 'terminate-owned-worker'
                $worker.process.Kill($true)
                $substep = 'wait-for-owned-worker'
                if (!$worker.process.WaitForExit(10000)) { throw 'Owned worker did not stop' }
            } else {
                $worker.record.stop = 'host-owned-exit'
            }
            $substep = 'read-worker-exit'
            Save-LiveProcessExit $Context $worker $errors
        } catch { $errors.Add("Worker PID $($worker.record.pid) teardown failed at $substep") }
        finally {
            try { $worker.process.Dispose() }
            catch { $errors.Add("Could not dispose worker PID $($worker.record.pid)") }
        }
    }
    $errors.ToArray()
}

function Save-LiveProcessExit($Context, $Child, [Collections.Generic.List[string]] $Errors) {
    $record = $Child.record
    if ($null -eq $record.exitObservedMilliseconds) {
        $record.exitObservedMilliseconds = $Context.clock.ElapsedMilliseconds
        $observedUtc = [DateTime]::UtcNow
        $record.exitedAt = $null
        $record.exitTimeStatus = 'unavailable'
        try {
            $exitTime = $Child.process.ExitTime
            $started = [DateTimeOffset]::MinValue
            if ($exitTime -is [DateTime] -and [DateTimeOffset]::TryParseExact(
                $record.startedAt, 'o', [cultureinfo]::InvariantCulture,
                [Globalization.DateTimeStyles]::None, [ref]$started)) {
                $exitUtc = $exitTime.ToUniversalTime()
                if ($exitUtc -lt $started.UtcDateTime -or $exitUtc -gt $observedUtc) {
                    $record.exitTimeStatus = 'invalid'
                } else {
                    $record.exitedAt = $exitUtc.ToString('o')
                    $record.exitTimeStatus = 'observed'
                }
            }
        } catch { $record.exitTimeStatus = 'unavailable' }
        $record.exit = $null
        try {
            $exitCode = $Child.process.ExitCode
            if ($exitCode -is [int]) { $record.exit = $exitCode }
        } catch { $record.exit = $null }
    }
    if ($record.exitTimeStatus -cne 'observed') {
        $Errors.Add("$($record.role) PID $($record.pid) teardown failed at read-exit-time ($($record.exitTimeStatus))")
    }
    if ($null -eq $record.exit) { $Errors.Add("$($record.role) PID $($record.pid) teardown failed at read-exit-code") }
}

function Start-LiveSessionClient($Context, [string] $Role, [string] $Player, [int] $Attempt, [string] $Script, [string] $ScriptSha256, [switch] $GameplayFixture) {
    if ($GameplayFixture) {
        $selected = if ($Role -ceq 'A') { $Context.trialClientStart.ClientA } elseif ($Role -ceq 'B') { $Context.trialClientStart.ClientB }
        $expectedPrefix = @('--gameplay-fixture',$Context.mode,$Role,'--')
        if ($Context.mode -cnotin 'GameplayZero','GameplayImpaired' -or !$selected -or
            ($selected.Prefix -join '|') -cne ($expectedPrefix -join '|') -or
            $Player -cne $Role -or $Attempt -ne 1 -or ($Role -ceq 'A' -and (!$Script -or $ScriptSha256 -cne $selected.RolePlan.Input.Sha256)) -or
            ($Role -ceq 'B' -and ($Script -or $ScriptSha256))) { throw 'Selected client lacks its accepted same-Host role.' }
    }
    $preparation = [ordered]@{
        clock='launcher-stopwatch'; ticksPerSecond=[Diagnostics.Stopwatch]::Frequency
        entryTicks=$Context.clock.ElapsedTicks
        pathCheckExitedTicks=$null; materializedCheckEnteredTicks=$null; materializedCheckExitedTicks=$null
        materializedCheckOutcome='not-entered'; issueEnteredTicks=$null; issueExitedTicks=$null
        issueOutcome='not-entered'; resultCheckEnteredTicks=$null; resultCheckExitedTicks=$null
        resultCheckOutcome='not-entered'; assemblyEnteredTicks=$null; assemblyExitedTicks=$null
        roleStartEnteredTicks=$null; roleStartExitedTicks=$null; roleStartOutcome='not-entered'
    }
    $launch = @{role=$Role; attempt=$Attempt; substep='verify-client-role-image-path'; preparationTiming=$preparation}
    $Context.launchAttempt = $launch
    $imageRole = if ($Role -ceq 'Incompatible') { 'incompatible' } else { 'client' }
    try {
        if (!$Context.images[$imageRole] -or !(Test-Path -LiteralPath $Context.images[$imageRole] -PathType Leaf)) {
            throw 'Pinned client executable is unavailable before Issue'
        }
    } finally { $preparation.pathCheckExitedTicks = $Context.clock.ElapsedTicks }
    $launch.substep = 'verify-materialized-input'
    $preparation.materializedCheckEnteredTicks = $Context.clock.ElapsedTicks
    try {
        $preparation.materializedCheckOutcome = if ($Script) { 'checking' } else { 'not-requested' }
        if ($Script -and (Get-FileHash -LiteralPath $Script).Hash -cne $ScriptSha256) {
            $preparation.materializedCheckOutcome = 'different'
            throw 'Materialized client input digest differs'
        }
        if ($Script) { $preparation.materializedCheckOutcome = 'matched' }
    } finally { $preparation.materializedCheckExitedTicks = $Context.clock.ElapsedTicks }
    $launch.substep = 'approved-issue-hook'
    $issue = @{operation='Issue';role=$Role;attempt=$Attempt;status='started';utc=[DateTime]::UtcNow.ToString('o');preparationTiming=$preparation}
    $Context.hookEvents.Add($issue)
    $childPerformance=$null; $hadChildPerformance=$false; $priorChildPerformance=$null; $childPerformanceAttached=$false
    try {
        if ($Context.hookContext -is [hashtable]) {
            $hadChildPerformance=$Context.hookContext.ContainsKey('_childPerformance')
            if ($hadChildPerformance) { $priorChildPerformance=$Context.hookContext['_childPerformance'] }
            $childPerformance=@{clock=$Context.clock;issueEnteredTicks=$null;attempted=0L;dropped=0L;unavailable=$false;rows=[Collections.Generic.List[object]]::new();gapClock=$Context.clock;gapAttempted=0L;gapDropped=0L;gapUnavailable=$false;gapLastTicks=$null;gapRows=[Collections.Generic.List[object]]::new();backendAttempted=0L;backendDropped=0L;backendUnavailable=$false;backendRows=[Collections.Generic.List[object]]::new()}
            $Context.hookContext['_childPerformance']=$childPerformance
            $childPerformanceAttached=$true
        }
    } catch { $childPerformance=$null }
    try {
        $preparation.issueEnteredTicks = $Context.clock.ElapsedTicks
        try { if ($childPerformance) { $childPerformance.issueEnteredTicks=$preparation.issueEnteredTicks } } catch { try { $childPerformance.unavailable=$true } catch {} }
        $preparation.issueOutcome = 'entered'
        $ticket = & $Context.hooks.Issue $Context.hookContext $Player $Attempt
        $preparation.issueOutcome = 'returned'
    }
    catch {
        $preparation.issueOutcome = 'threw'
        $issue.status = 'failed'; $issue.failure = 'opaque-hook-threw'
        throw "Approved connection hook failed for $Role"
    }
    finally {
        $preparation.issueExitedTicks = $Context.clock.ElapsedTicks
        $issue.finishedUtc = [DateTime]::UtcNow.ToString('o')
        try {
            if ($childPerformance) {
                if ($childPerformance.backendAttempted -gt $childPerformance.attempted -or $childPerformance.backendRows.Count -gt $childPerformance.attempted) { throw 'Anonymous body accounting unavailable' }
                $issue.backendBodyPerformance=[ordered]@{schemaVersion=1;clock='private-child-stopwatch';attemptedRows=$childPerformance.attempted;droppedRows=($childPerformance.attempted-$childPerformance.backendRows.Count);unavailable=($childPerformance.backendUnavailable -or $childPerformance.backendAttempted -ne $childPerformance.attempted);rows=@($childPerformance.backendRows.ToArray())}
            } else { $issue.backendBodyPerformance=@{schemaVersion=1;unavailable=$true} }
        } catch { $issue.backendBodyPerformance=@{schemaVersion=1;unavailable=$true} }
        try {
            if ($childPerformance) {
                $issue.childPerformance=[ordered]@{schemaVersion=2;clock='launcher-stopwatch';ticksPerSecond=[Diagnostics.Stopwatch]::Frequency;issueEnteredTicks=$preparation.issueEnteredTicks;issueExitedTicks=$preparation.issueExitedTicks;attemptedChildren=$childPerformance.attempted;droppedChildren=$childPerformance.dropped;unavailable=$childPerformance.unavailable;rows=@($childPerformance.rows.ToArray())}
            } else { $issue.childPerformance=@{schemaVersion=2;unavailable=$true} }
        } catch { $issue.childPerformance=@{schemaVersion=2;unavailable=$true} }
        finally {
            try {
                if ($childPerformance) {
                    $issue.issueGapPerformance=[ordered]@{schemaVersion=1;clock='launcher-stopwatch';ticksPerSecond=[Diagnostics.Stopwatch]::Frequency;issueEnteredTicks=$preparation.issueEnteredTicks;issueExitedTicks=$preparation.issueExitedTicks;attemptedRows=$childPerformance.gapAttempted;droppedRows=$childPerformance.gapDropped;unavailable=$childPerformance.gapUnavailable;rows=@($childPerformance.gapRows.ToArray())}
                } else { $issue.issueGapPerformance=[ordered]@{schemaVersion=1;clock='launcher-stopwatch';ticksPerSecond=[Diagnostics.Stopwatch]::Frequency;issueEnteredTicks=$preparation.issueEnteredTicks;issueExitedTicks=$preparation.issueExitedTicks;attemptedRows=0L;droppedRows=0L;unavailable=$true;rows=@()} }
            } catch {
                $knownAttempted=0L
                try {if($childPerformance.gapAttempted -is [long] -and $childPerformance.gapAttempted -ge 0){$knownAttempted=$childPerformance.gapAttempted}}catch{}
                $issue.issueGapPerformance=[ordered]@{schemaVersion=1;clock='launcher-stopwatch';ticksPerSecond=[Diagnostics.Stopwatch]::Frequency;issueEnteredTicks=$preparation.issueEnteredTicks;issueExitedTicks=$preparation.issueExitedTicks;attemptedRows=$knownAttempted;droppedRows=$knownAttempted;unavailable=$true;rows=@()}
            }
            try {
                if ($childPerformanceAttached) {
                    if ($hadChildPerformance) { $Context.hookContext['_childPerformance']=$priorChildPerformance }
                    else { $Context.hookContext.Remove('_childPerformance') }
                }
            } catch { $issue.childPerformance=@{schemaVersion=2;unavailable=$true} }
        }
    }
    $launch.substep = 'validate-opaque-issue-result'
    $preparation.resultCheckEnteredTicks = $Context.clock.ElapsedTicks
    try {
        if ($ticket -isnot [string] -or ![IO.Path]::IsPathFullyQualified($ticket)) {
            $preparation.resultCheckOutcome = 'invalid'
            $issue.status = 'invalid-result'
            throw 'Approved hook did not return one opaque connection-file path'
        }
        $preparation.resultCheckOutcome = 'valid'
    } finally { $preparation.resultCheckExitedTicks = $Context.clock.ElapsedTicks }
    $issue.status = 'path-returned'
    $launch.substep = 'assemble-client-start'
    $preparation.assemblyEnteredTicks = $Context.clock.ElapsedTicks
    $arguments = @('--join','movement',$Context.hookContext.endpoint,$ticket)
    if ($Script) { $arguments += @('--script',$Script) }
    if ($GameplayFixture) { $arguments = $expectedPrefix + $arguments }
    $preparation.assemblyExitedTicks = $Context.clock.ElapsedTicks
    $preparation.roleStartEnteredTicks = $Context.clock.ElapsedTicks
    $preparation.roleStartOutcome = 'entered'
    try {
        Start-LiveRole $Context $Role $Attempt $arguments $Context.hookContext.workingDirectory
        $preparation.roleStartOutcome = 'returned'
    } finally {
        $preparation.roleStartExitedTicks = $Context.clock.ElapsedTicks
    }
    $issue.process = $Context.active[$Role].record.identity
}

# Passive selected INNER object observations only. No process/stream IO or waits.
function Test-LiveInnerSameObject($Left,$Right) {
    $null -ne $Left -and $null -ne $Right -and
        [object]::ReferenceEquals($Left.PSObject.BaseObject,$Right.PSObject.BaseObject)
}
function Test-LiveInnerSelected($Context) {
    $Context -is [Collections.IDictionary] -and $Context.ContactDenialStartupData -and
        $Context.ContactDenialStartupData.Kind -ceq 'SupervisedContactDenial' -and $Context.mode -ceq 'ContactDenial'
}
function Set-LiveInnerObservationUnknown($Context,[string]$Reason,$Child=$null) {
    try {
        if(!(Test-LiveInnerSelected $Context) -or ($Child -and $Child.record.role -cnotin @('Host','A','B'))){return}
        $state=$Context.ContactDenialInnerObservation
        if($state -is [Collections.IDictionary]) {
            $state.Unknown=$true
            if($state.Reasons.Count -lt 16){$state.Reasons[$Reason]=$true}
        } else { $Context.ContactDenialInnerObservationFault=$Reason }
    } catch { } # Observation failure never masks existing control/cleanup errors.
}
function Test-LiveInnerContinuity($Context,$State) {
    $data=$Context.ContactDenialStartupData
    (Test-LiveInnerSameObject $Context $State.ContextObject) -and
        (Test-LiveInnerSameObject $data $State.HolderObject) -and (Test-LiveInnerSameObject $data.Selection $State.SelectionObject) -and
        $data.ScopeToken -is [uint64] -and $data.ScopeToken -ne 0 -and $data.ScopeToken -eq $State.Token -and
        $Context.runId -ceq $State.RunId -and $Context.identity -eq $State.Run -and
        $data.Selection.Run -eq $State.Run -and $data.Selection.Session -eq $State.Session -and $data.Selection.HostProcess -eq $State.HostCapture -and $data.Selection.RunId -ceq $State.RunId
}
function Get-LiveInnerCurrentReferences($Child) {
    if(!$Child -or !$Child.record -or !$Child.process -or $Child.contactDenialSourcePair.Count -ne 2 -or
       $Child.streams.Count -ne 2 -or $Child.pumps.Count -ne 2){return}
    $refs=@($Child.process,$Child.contactDenialSourcePair[0],$Child.contactDenialSourcePair[1],$Child.streams[0],$Child.streams[1],$Child.pumps[0],$Child.pumps[1])
    if(@($refs|Where-Object {$null -eq $_}).Count){return}
    if($refs[5] -isnot [Threading.Tasks.Task] -or $refs[6] -isnot [Threading.Tasks.Task]){return}
    # Only the native process/source/destination objects must be disjoint. Tasks
    # can legitimately share a completed singleton; each is bound to its actual pair.
    for($i=0;$i -lt 5;$i++){for($j=$i+1;$j -lt 5;$j++){
        if(Test-LiveInnerSameObject $refs[$i] $refs[$j]){return}
    }}
    return ,$refs
}
function Save-LiveContactDenialInnerAcquisition($Context,$Child) {
 try {
    if(!(Test-LiveInnerSelected $Context) -or $Child.record.role -cnotin @('Host','A','B')){return}
    $refs=Get-LiveInnerCurrentReferences $Child
    $role=$Child.record.role;$data=$Context.ContactDenialStartupData
    if(!$refs -or $role -cnotin @('Host','A','B') -or $Child.record.attempt -ne 1 -or
       $Child.record.identity -isnot [long] -or $Child.record.identity -le 0 -or
       $Child.record.log -isnot [string] -or $Child.record.stderr -isnot [string] -or
       $Child.record.log -cnotmatch '\A[a-z0-9-]+\.log\z' -or $Child.record.stderr -cnotmatch '\A[a-z0-9-]+\.stderr\.log\z'){
        Set-LiveInnerObservationUnknown $Context 'incomplete-acquisition';return
    }
    $state=$Context.ContactDenialInnerObservation
    if(!$state){
        # No constructor accepts an absent process/stream witness. First actual
        # complete Host acquisition anchors the existing local Context and holder.
        if($role -cne 'Host' -or $data.ScopeToken -isnot [uint64] -or !$data.ScopeToken -or
           $data.Selection.Run -ne $Context.identity -or $data.Selection.Session -ne $Context.identity -or
           $data.Selection.HostProcess -ne $Child.record.identity){return}
        $state=@{ContextObject=$Context;HolderObject=$data;SelectionObject=$data.Selection;RunId=$Context.runId;Run=$Context.identity;
            Session=$data.Selection.Session;HostCapture=$data.Selection.HostProcess;Token=$data.ScopeToken;Subjects=@{};Reasons=@{};Unknown=$false}
        $Context.ContactDenialInnerObservation=$state
        if($Context.ContactDenialInnerObservationFault){Set-LiveInnerObservationUnknown $Context $Context.ContactDenialInnerObservationFault}
    }
    if(!(Test-LiveInnerContinuity $Context $state)){
        Set-LiveInnerObservationUnknown $Context 'scope-context-or-holder-changed';return
    }
    if($state.Subjects.Contains($role)){Set-LiveInnerObservationUnknown $Context 'original-label-reused';return}
    foreach($existing in $state.Subjects.Values){
        if($existing.Capture -eq $Child.record.identity){Set-LiveInnerObservationUnknown $Context 'capture-reused';return}
        for($i=0;$i -lt 5;$i++){for($j=0;$j -lt 5;$j++){
            if(Test-LiveInnerSameObject $refs[$i] $existing.References[$j]){
                Set-LiveInnerObservationUnknown $Context 'native-process-or-stream-reused';return
            }
        }}
    }
    $state.Subjects[$role]=@{ChildObject=$Child;RecordObject=$Child.record;References=$refs;
        Role=$role;Capture=$Child.record.identity;StdoutLeaf=$Child.record.log;StderrLeaf=$Child.record.stderr;TokenAtAcquisition=$data.ScopeToken;
        Terminal=$null;Drain=$null;Cleanup=$null;ExitStatus=$null;TokenAtTerminal=$null;TokenAtCleanup=$null}
 } catch {Set-LiveInnerObservationUnknown $Context 'acquisition-observation-failed'}
}
function Get-LiveInnerOriginalBinding($Context,$Child) {
    $state=$Context.ContactDenialInnerObservation
    if(!$state){return}
    if(!(Test-LiveInnerContinuity $Context $state)){
        Set-LiveInnerObservationUnknown $Context 'scope-context-or-holder-changed';return
    }
    $binding=$state.Subjects[$Child.record.role]
    $refs=Get-LiveInnerCurrentReferences $Child
    if(!$binding -or !$refs -or !(Test-LiveInnerSameObject $Child $binding.ChildObject) -or
       !(Test-LiveInnerSameObject $Child.record $binding.RecordObject) -or
       $Child.record.role -cne $binding.Role -or $Child.record.attempt -ne 1 -or $Child.record.identity -ne $binding.Capture -or $Child.record.log -cne $binding.StdoutLeaf -or $Child.record.stderr -cne $binding.StderrLeaf){
        Set-LiveInnerObservationUnknown $Context 'original-child-or-record-substituted';return
    }
    for($i=0;$i -lt 7;$i++){
        if(!(Test-LiveInnerSameObject $refs[$i] $binding.References[$i])){
            Set-LiveInnerObservationUnknown $Context 'original-process-stream-or-task-substituted';return
        }
    }
    return $binding
}
function Save-LiveContactDenialInnerTerminalDrain($Context,$Child,$NativeTerminalObserved,$DrainObserved) {
 try {
    if(!(Test-LiveInnerSelected $Context) -or $Child.record.role -cnotin @('Host','A','B')){return}
    $binding=Get-LiveInnerOriginalBinding $Context $Child
    if(!$binding){return}
    if($NativeTerminalObserved -isnot [bool] -or !$NativeTerminalObserved -or
       $DrainObserved -isnot [bool] -or !$DrainObserved -or $Child.record.exit -isnot [int] -or
       !$binding.References[5].IsCompletedSuccessfully -or !$binding.References[6].IsCompletedSuccessfully){
        Set-LiveInnerObservationUnknown $Context 'terminal-or-original-drain-incomplete';return
    }
    if($binding.Terminal -eq $true -and $binding.ExitStatus -ne $Child.record.exit){
        Set-LiveInnerObservationUnknown $Context 'terminal-status-changed';return
    }
    $binding.Terminal=$true;$binding.Drain=$true;$binding.ExitStatus=$Child.record.exit
    $binding.TokenAtTerminal=$Context.ContactDenialStartupData.ScopeToken
 } catch {Set-LiveInnerObservationUnknown $Context 'terminal-observation-failed'}
}
function Save-LiveContactDenialInnerCleanup($Context,$Child) {
 try {
    if(!(Test-LiveInnerSelected $Context) -or $Child.record.role -cnotin @('Host','A','B')){return}
    $binding=Get-LiveInnerOriginalBinding $Context $Child
    if(!$binding){return}
    # Called ONLY after the existing cursor/stream/process Dispose calls return.
    $binding.Cleanup=$true;$binding.TokenAtCleanup=$Context.ContactDenialStartupData.ScopeToken
    if($binding.Terminal -ne $true -or $binding.Drain -ne $true){
        Set-LiveInnerObservationUnknown $Context 'cleanup-without-observed-terminal-drain'
    }
 } catch {Set-LiveInnerObservationUnknown $Context 'cleanup-observation-failed'}
}
function Get-LiveContactDenialInnerObservation($Context) {
 try {
    if(!(Test-LiveInnerSelected $Context)){return}
    $state=$Context.ContactDenialInnerObservation;$subjects=@();$missing=@()
    foreach($role in @('Host','A','B')){
        $binding=if($state){$state.Subjects[$role]}else{$null}
        if(!$binding){$missing+=$role;continue}
        $null=Get-LiveInnerOriginalBinding $Context $binding.ChildObject
        if($binding.Terminal -eq $true -and $binding.ChildObject.record.exit -ne $binding.ExitStatus){Set-LiveInnerObservationUnknown $Context 'terminal-status-changed'}
        $subjects+=@{Role=$binding.Role;Capture=$binding.Capture;StdoutLeaf=$binding.StdoutLeaf;StderrLeaf=$binding.StderrLeaf;Acquired=$true;
            Terminal=$binding.Terminal;Drained=$binding.Drain;Cleanup=$binding.Cleanup;ExitStatus=$binding.ExitStatus;
            SameOriginalObjectsAtTerminal=if($binding.Terminal -eq $true){$true}else{$null};SameOriginalObjectsAtCleanup=if($binding.Cleanup -eq $true){$true}else{$null};
            TokenAtAcquisition=$binding.TokenAtAcquisition;TokenAtTerminal=$binding.TokenAtTerminal;TokenAtCleanup=$binding.TokenAtCleanup}
    }
    $complete=$state -and !$state.Unknown -and !$missing.Count -and
        @($subjects|Where-Object {$_.Terminal -ne $true -or $_.Drained -ne $true -or $_.Cleanup -ne $true}).Count -eq 0 -and
        (Test-LiveInnerContinuity $Context $state)
    @{kind='contactDenialInnerObjectsV1';RunId=if($state){$state.RunId}else{$null};Run=if($state){$state.Run}else{$null};Session=if($state){$state.Session}else{$null};EvidenceState=if($complete){'ObservedInnerEdges'}else{'Unknown'};
        Subjects=$subjects;MissingOriginals=$missing;Reasons=if($state){@($state.Reasons.Keys|Sort-Object)}else{@('no-complete-native-acquisition')};
        LifetimeReview=$null;SharedScopeReview=$null}
 } catch {
    @{kind='contactDenialInnerObjectsV1';EvidenceState='Unknown';Reasons=@('snapshot-unavailable');LifetimeReview=$null;SharedScopeReview=$null}
 }
}


