function Start-LiveRole($Context, [string] $Role, [int] $Attempt, [string[]] $Arguments, [string] $WorkingDirectory) {
    $stem = switch ($Role) { Host { 'host' } Blank { 'blank-client' } A { 'client-a' } B { 'client-b' } BClean { 'client-b-2' } BCrash { 'client-b-3' } Incompatible { 'client-incompatible' } }
    $imageRole = switch ($Role) { Host { 'server' } Incompatible { 'incompatible' } default { 'client' } }
    $image = $Context.images[$imageRole]
    if ((Get-FileHash -LiteralPath $image).Hash -cne $Context.artifacts[$imageRole]) {
        throw "Role image changed before $Role launch"
    }
    if ($Role -ceq 'Host' -and
        (Get-FileHash -LiteralPath $Context.images.worker).Hash -cne $Context.artifacts.worker) {
        throw 'Adjacent worker changed before host launch'
    }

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
    if (Test-Path -LiteralPath $quitPath) { throw 'Quit marker must be absent before launch' }
    $frameDirectory = $null
    $authority = $null
    $info.Environment['WRECKSHOP_LIVE_TRACE'] = Join-Path $Context.paths.logs $trace
    $info.Environment['WRECKSHOP_LIVE_RUN_ID'] = [string]$Context.identity
    $info.Environment['WRECKSHOP_LIVE_SESSION_ID'] = [string]$Context.identity
    $info.Environment['WRECKSHOP_LIVE_PROCESS_ID'] = [string]$identity
    if ($Role -ceq 'Host') {
        $info.Environment['WRECKSHOP_HOST_QUIT_FILE'] = $quitPath
        $authority = "$trace.authority.jsonl"
        $info.Environment['WRECKSHOP_WORKER_LOG'] = Join-Path $Context.paths.logs 'worker.log'
        $info.Environment['WRECKSHOP_LIVE_WORKER_SHA256'] = $Context.artifacts.worker
    } else {
        # UI4 resolves .data from the staged client cwd. The stage itself is
        # inside this run's testing root, so neither client writes primary data.
        $frames = Join-Path $WorkingDirectory ".data/frames-$stem"
        $frameDirectory = Get-RunRelativePath $Context.paths.testing $frames
        if (Test-Path -LiteralPath $frames) { throw 'Frame directory must be new for this attempt' }
        [void][IO.Directory]::CreateDirectory($frames)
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
        quitMarker=$quitName; quitRequestedAt=$null; exitedAt=$null; exit=$null; stop=$null; stopDiagnostics=$null
        baselineEpoch=$null; crashObservedTick=$null
    }
    $streams = [Collections.Generic.List[object]]::new()
    try {
        foreach ($name in $record.log, $record.stderr) {
            $streams.Add([IO.FileStream]::new((Join-Path $Context.paths.logs $name),
                [IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::Read,1))
        }
        $process = [Diagnostics.Process]::Start($info)
    } catch {
        foreach ($stream in $streams) { $stream.Dispose() }
        throw
    }
    $child = @{ process=$process; record=$record; streams=$streams; pumps=@(); cursors=@() }
    $Context.children.Add($child)
    $Context.active[$Role] = $child
    $record.pid = $process.Id
    $record.startedAt = $process.StartTime.ToUniversalTime().ToString('o')
    $child.pumps = @($process.StandardOutput.BaseStream.CopyToAsync($streams[0]),
        $process.StandardError.BaseStream.CopyToAsync($streams[1]))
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
        $Context.workers.Add(@{process=$process; record=[ordered]@{
            role='Worker'; pid=$process.Id; startedAt=$match.CreationDate.ToUniversalTime().ToString('o'); hostPid=$hostId
            identity=$Context.processSeed + 100 + $Context.workers.Count; log='worker.log'; exitedAt=$null; exit=$null; stop=$null
        }})
        $process = $null
    } finally { if ($process) { $process.Dispose() } }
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
    if (!$process.WaitForExit([int]($seconds * 1000))) { throw "$Role did not stop within its deadline" }
    $child.record.exitedAt = $process.ExitTime.ToUniversalTime().ToString('o')
    $child.record.exit = $process.ExitCode
    if (![Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]$child.pumps, 5000)) { throw "$Role stop logs did not drain" }
    $stdout = @(Get-Content -LiteralPath (Join-Path $Context.paths.logs $child.record.log) |
        Where-Object { $_ -cmatch '^(?:host_stop|client_leave) ' })
    $stderr = @(Get-Content -LiteralPath (Join-Path $Context.paths.logs $child.record.stderr) |
        Where-Object { $_ -cmatch '^(?:host stop |client_leave phase=failed)' })
    $child.record.stopDiagnostics = Confirm-LiveStopTrace $Role $Mode $child.record.baselineEpoch $process.ExitCode $stdout $stderr
    $Context.active.Remove($Role)
}

function Close-LiveProcesses($Context) {
    $errors = [Collections.Generic.List[string]]::new()
    $children = $Context.children.ToArray()
    [Array]::Reverse($children)
    foreach ($child in $children) {
        $process = $child.process
        try {
            if (!$process.HasExited) {
                $child.record.stop = 'emergency'
                $process.Kill($true)
                if (!$process.WaitForExit(10000)) { throw 'Owned process did not stop' }
            }
            $child.record.exitedAt = $process.ExitTime.ToUniversalTime().ToString('o')
            $child.record.exit = $process.ExitCode
            if ($child.pumps.Count -and ![Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]$child.pumps, 5000)) {
                throw 'Role logs did not drain'
            }
        } catch { $errors.Add("Could not finalize $($child.record.role) process or logs") }
        finally {
            foreach ($cursor in $child.cursors) { $cursor.reader.Dispose() }
            foreach ($stream in $child.streams) { $stream.Dispose() }
            $process.Dispose()
        }
    }
    foreach ($worker in $Context.workers) {
        try {
            if (!$worker.process.HasExited) {
                $errors.Add('The host left a live worker after shutdown')
                $worker.record.stop = 'emergency'
                $worker.process.Kill($true)
                if (!$worker.process.WaitForExit(10000)) { throw 'Owned worker did not stop' }
            } else {
                $worker.record.stop = 'host-owned-exit'
            }
            $worker.record.exitedAt = $worker.process.ExitTime.ToUniversalTime().ToString('o')
            $worker.record.exit = $worker.process.ExitCode
        } catch { $errors.Add('Could not finalize the observed worker process') }
        finally { $worker.process.Dispose() }
    }
    $errors.ToArray()
}

function Start-LiveSessionClient($Context, [string] $Role, [string] $Player, [int] $Attempt, [string] $Script, [string] $ScriptSha256) {
    if ($Script -and (Get-FileHash -LiteralPath $Script).Hash -cne $ScriptSha256) { throw 'Materialized client input digest differs' }
    $issue = @{operation='Issue';role=$Role;attempt=$Attempt;status='started';utc=[DateTime]::UtcNow.ToString('o')}
    $Context.hookEvents.Add($issue)
    try { $ticket = & $Context.hooks.Issue $Context.hookContext $Player $Attempt }
    catch { $issue.status = 'failed'; throw "Approved connection hook failed for $Role" }
    finally { $issue.finishedUtc = [DateTime]::UtcNow.ToString('o') }
    if ($ticket -isnot [string] -or ![IO.Path]::IsPathFullyQualified($ticket)) {
        $issue.status = 'invalid-result'
        throw 'Approved hook did not return one opaque connection-file path'
    }
    $issue.status = 'path-returned'
    $arguments = @('--join','movement',$Context.hookContext.endpoint,$ticket)
    if ($Script) { $arguments += @('--script',$Script) }
    Start-LiveRole $Context $Role $Attempt $arguments $Context.hookContext.workingDirectory
    $issue.process = $Context.active[$Role].record.identity
}
