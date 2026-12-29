function Assert-LivePinnedRows($Expected, $Observed, [string[]] $Fields, [string] $Description) {
    if (!$Expected.Count -or $Expected.Count -ne $Observed.Count) { throw "Reviewed $Description count differs" }
    for ($index = 0; $index -lt $Observed.Count; $index++) {
        $actual = $Observed[$index]
        $pin = $Expected[$index]
        foreach ($field in $Fields) {
            $value = $pin[$field]
            $typed = if ($field -ceq 'Length') { $value -is [int] -or $value -is [long] } else { $value -is [string] }
            if (!$typed -or $actual[$field] -cne $value) {
                throw "Reviewed $Description $field differs at row $($index + 1)"
            }
        }
    }
}

function Assert-LiveSessionStage($Pins, $Stage, $Images, [string] $Root) {
    foreach ($role in 'client','server','worker') {
        $identity = @($Stage.Programs | Where-Object Role -CEQ $role)
        $path = Get-RunRelativePath $Root $Images[$role]
        if ($identity.Count -ne 1 -or $identity[0].Path -cne $path) { throw "Launcher $role path differs from stage identity" }
    }
    Assert-LivePinnedRows $Pins.RoleArtifacts $Stage.Programs @('Role','Path','Length','Sha256') 'role artifact'
    Assert-LivePinnedRows $Pins.StageFiles $Stage.Files @('Path','Length','Sha256') 'stage file'
    if ($Pins.ArtifactSha256.Count -ne 4) { throw 'Reviewed artifact set differs' }
    foreach ($key in 'client','server','worker','module') {
        if ($Stage.ArtifactSha256[$key] -cne $Pins.ArtifactSha256[$key]) { throw "Reviewed $key digest differs" }
    }
}

# Keep the original session failure first even if publishing either record fails.
function Publish-LiveSessionResult($RunPaths, $Manifest, $Receipt, $Failure) {
    $Receipt.launcher = 'launcher.json'
    $Receipt.launcherSha256 = $null
    try {
        $path = Join-Path $RunPaths.validation $Receipt.launcher
        $Manifest | ConvertTo-Json -Depth 32 -WarningAction Stop | Set-Content -LiteralPath $path -Encoding utf8 -ErrorAction Stop
        $Receipt.launcherSha256 = (Get-FileHash -LiteralPath $path -ErrorAction Stop).Hash
    } catch {
        $Failure = (@($Failure, 'Launcher manifest publication failed') | Where-Object { $_ }) -join '; '
    }
    $Receipt.exitCode = if ($Failure) { 1 } else { 0 }
    $Receipt.result = if ($Failure) { 'fail' } else { 'pass' }
    if ($Failure) { $Receipt.error = $Failure }
    try { $null = Write-RunReceipt $RunPaths $Receipt }
    catch {
        return (@($Failure, 'Session receipt publication failed') | Where-Object { $_ }) -join '; '
    }
    if ($Failure) { return $Failure }
    if ($Receipt.result -cne 'pass' -or $Receipt.exitCode -isnot [int] -or $Receipt.exitCode -ne 0) {
        return 'Session receipt rejected the result'
    }
}

function Write-LiveMaterializedPlan($Plan, [string] $Validation) {
    $path = Join-Path $Validation 'materialized-plan.json'
    $utf8 = [Text.UTF8Encoding]::new($false)
    $json = ($Plan | ConvertTo-Json -Depth 32 -WarningAction Stop) + "`n"
    $file = [IO.File]::Open($path, 'CreateNew', 'Write', 'Read')
    try { $file.Write($utf8.GetBytes($json)) }
    finally { $file.Dispose() }
    (Get-FileHash -LiteralPath $path).Hash
}

function Read-LivePublicControlReceipt([string] $Testing, [string] $EvidenceId, [int] $Ordinal) {
    if ($EvidenceId -cnotmatch '\A(connection-evidence-[0-9a-f]{32})/(control-([1-9][0-9]*)\.json)@([0-9A-F]{64})\z' -or
        $Matches[3] -cne [string]$Ordinal) { throw 'Control evidence pointer does not match the requested ordinal' }
    $directoryName = $Matches[1]
    $fileName = $Matches[2]
    $digest = $Matches[4]
    $directory = Get-Item -LiteralPath (Join-Path $Testing $directoryName) -Force
    if (!$directory.PSIsContainer -or ($directory.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Control evidence directory must be an ordinary run-local directory'
    }
    $file = Get-Item -LiteralPath (Join-Path $directory.FullName $fileName) -Force
    if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Control evidence receipt must be an ordinary run-local file'
    }
    $stream = [IO.File]::Open($file.FullName,'Open','Read','Read')
    try {
        if ($stream.Length -le 0 -or $stream.Length -gt 4096) { throw 'Control evidence receipt size is outside the public contract' }
        $size = [int]$stream.Length
        $reader = [IO.BinaryReader]::new($stream)
        $bytes = $reader.ReadBytes($size)
        if ($bytes.Length -ne $size) { throw 'Control evidence receipt changed while being read' }
    } finally { $stream.Dispose() }
    if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) -cne $digest) {
        throw 'Control evidence receipt does not match the pinned bytes'
    }
    @{
        path="$directoryName/$fileName"; sha256=$digest
        public=(ConvertFrom-Json -InputObject ([Text.UTF8Encoding]::new($false,$true).GetString($bytes)) -AsHashtable)
    }
}

function Confirm-LivePublicControlReceipt($Context, $HostRecord, $Step, $Proof, [long] $NotBeforeTick) {
    $ordinal = $Context.controls.Count + 1
    $evidence = Read-LivePublicControlReceipt $Context.paths.testing $Proof.EvidenceId $ordinal
    $receipt = $evidence.public
    $fields = @('Control','Tick','EvidenceId','Status','EffectiveMask','WorkerIncarnation','ServerPid',
        'RunId','SessionId','ProcessIdentity','Reason','Scope')
    if ($receipt -isnot [Collections.IDictionary] -or $receipt.Count -ne $fields.Count -or
        @($fields | Where-Object { $_ -cnotin $receipt.Keys }).Count) {
        throw 'Control evidence receipt fields differ from the public contract'
    }
    $scope = switch -CaseSensitive ($Step.Control) {
        { $_ -cin @('expired-generation','bad-second-command','bad-worker-reply') } { 'armedHostValidatorFixture' }
        'worker-interrupted' { 'armedOwnedWorkerLoss' }
        'fresh-worker-control' { 'recoveryReady' }
        default { 'nativeHostOperation' }
    }
    foreach ($key in 'Tick','ServerPid','RunId','SessionId','ProcessIdentity','EffectiveMask') {
        if ($receipt[$key] -isnot [int] -and $receipt[$key] -isnot [long]) { throw "Control evidence has an invalid numeric $key" }
    }
    $incarnation = $receipt.WorkerIncarnation
    if (($null -ne $incarnation -and (($incarnation -isnot [int] -and $incarnation -isnot [long]) -or $incarnation -le 0)) -or
        ($scope -cin @('armedOwnedWorkerLoss','recoveryReady') -and $null -eq $incarnation)) {
        throw 'Control evidence worker incarnation differs from the public contract'
    }
    $nativeId = 'host-control-{0}-{1}-{2}' -f $HostRecord.pid,$ordinal,$receipt.Tick
    if ($receipt.Control -cne $Step.Control -or $receipt.Tick -ne $Proof.Tick -or $receipt.Tick -lt $NotBeforeTick -or
        $receipt.Tick -ge $Step.BeforeTick -or $receipt.Scope -cne $scope -or $Proof.Scope -cne $scope -or
        $receipt.Status -cne 'applied' -or $null -ne $receipt.Reason -or $receipt.EffectiveMask -notin 0..7 -or
        $Context.identity -le 0 -or $HostRecord.role -cne 'Host' -or $HostRecord.attempt -ne 1 -or
        $HostRecord.pid -le 0 -or $HostRecord.identity -le 0 -or
        $receipt.RunId -ne $Context.identity -or $receipt.SessionId -ne $Context.identity -or
        $receipt.ServerPid -ne $HostRecord.pid -or $receipt.ProcessIdentity -ne $HostRecord.identity -or
        $receipt.EvidenceId -cne $nativeId) { throw 'Control evidence does not match the observed request and owned host' }
    @{
        name=$Step.Control; tick=$receipt.Tick; evidenceId=$Proof.EvidenceId
        role=$HostRecord.role; attempt=$HostRecord.attempt; process=$HostRecord.identity
        scope=$scope; receiptPath=$evidence.path; receiptSha256=$evidence.sha256; nativeEvidenceId=$nativeId
        workerIncarnation=$incarnation; serverPid=$HostRecord.pid; requestOrdinal=$ordinal
        notBeforeTick=$NotBeforeTick; beforeTick=$Step.BeforeTick
    }
}

function Set-LiveSessionAdmissions($Context, $Admissions, [string[]] $Roles) {
    $children = @($Context.children | ForEach-Object { $_.record })
    $players = @{}
    foreach ($role in $Roles) {
        $record = @($children | Where-Object role -CEQ $role)
        if ($record.Count -ne 1 -or !$record[0].baselineEpoch) { throw 'Authority capture is missing a client attempt baseline' }
        $binding = Get-LiveObservedAdmission $Admissions $record[0].baselineEpoch
        $player = if ($role -ceq 'A') { 'A' } else { 'B' }
        if ($players.ContainsKey($player) -and $players[$player] -ne $binding.player) {
            throw 'Authority capture changed stable player across attempts'
        }
        $players[$player] = $binding.player
        $record[0].peer = $binding.peer
        $record[0].admissionSequence = $binding.sequence
    }
    if ($players.ContainsKey('A') -and $players.A -eq $players.B) { throw 'Authority capture bound both clients to the same player' }
}

function Confirm-LiveFirstReturn($First, $Entry, $Next, $Actor, $Retirements, $Effects, $Fresh, $Away) {
    # Local disconnect and Host retirement are separate observations. Preserve the native reason.
    $rows = @($Retirements | Where-Object epoch -EQ $Entry.epoch)
    # A leaving client reports its last confirmation and can trail the Host's recovery checkpoint.
    $actions = @($Effects | Where-Object {
        $_.tick -gt $Fresh -and $_.tick -le $Away
    })
    if ($First.stopDiagnostics.verdict -cne 'client-local-disconnect' -or $First.stopDiagnostics.epoch -ne $Entry.epoch -or
        !$First.stopDiagnostics.requestedTick -or $rows.Count -ne 1 -or $actions.Count -ne 2) {
        throw 'First return lacks the local leave, unique Host retirement or two intervening actions'
    }
    $retired = $rows[0]
    $take,$move = $actions
    foreach ($item in $retired,$take,$move) {
        foreach ($key in 'tick','sequence','peer','epoch','player') {
            if (($item[$key] -isnot [long] -and $item[$key] -isnot [int]) -or $item[$key] -lt 1) {
                throw 'First return has an invalid native action or retirement field'
            }
        }
    }
    foreach ($row in $actions) {
        foreach ($key in 'targetTick','bodyId','inputSequence') {
            if (($row[$key] -isnot [long] -and $row[$key] -isnot [int]) -or $row[$key] -lt 1) {
                throw 'First return has an invalid applied input coordinate'
            }
        }
    }
    if (!$take.Contains('beforeOwner') -or $null -ne $take.beforeOwner -or
        $take.bodyId -ne $move.bodyId -or $take.inputSequence -ge $move.inputSequence -or
        ($move.requestId -isnot [long] -and $move.requestId -isnot [int]) -or $move.requestId -lt 1 -or
        ($move.beforeXMm -isnot [long] -and $move.beforeXMm -isnot [int]) -or
        ($move.afterXMm -isnot [long] -and $move.afterXMm -isnot [int])) {
        throw 'First return lacks released control and a linked motion on the same body'
    }
    if ($retired.peer -ne $Entry.peer -or $retired.player -ne $Entry.player -or
        $retired.reason -isnot [string] -or $retired.reason -cnotin 'unknown','clean' -or
        $retired.tick -lt $Fresh -or $retired.tick -lt $First.stopDiagnostics.requestedTick -or $retired.tick -gt $take.tick -or
        $retired.sequence -le $Entry.sequence -or $retired.sequence -ge $take.sequence -or
        $take.tick -le $First.stopDiagnostics.requestedTick -or
        $take.action -cne 'take' -or $take.afterOwner -ne $Actor.player -or $take.tick -ge $move.tick -or
        $take.sequence -ge $move.sequence -or $move.action -cne 'right' -or $move.afterXMm - $move.beforeXMm -ne 10 -or
        $move.sequence -ge $Next.sequence -or $Next.player -ne $Entry.player -or $Next.peer -eq $Entry.peer) {
        throw 'First return lacks ordered B retirement and A control and movement before readmission'
    }
    foreach ($row in $actions) {
        if ($row.peer -ne $Actor.peer -or $row.epoch -ne $Actor.epoch -or $row.player -ne $Actor.player -or
            $row.targetTick -ne $row.tick) { throw 'First return action does not match original A' }
    }
    @{retirement=$retired.sequence; reason=$retired.reason; take=$take.sequence; move=$move.sequence}
}

function Set-LiveObservedAdmissions($Context, $Admissions, $Retirements, $Effects) {
    Set-LiveSessionAdmissions $Context $Admissions @('A','B','BClean','BCrash')
    $children = @($Context.children | ForEach-Object { $_.record })
    $first = @($children | Where-Object role -CEQ 'B')[0]
    $originalA = @($children | Where-Object role -CEQ 'A')[0]
    $away = @($Context.phases | Where-Object signal -CEQ 'b-clean-away')
    $fresh = @($Context.phases | Where-Object signal -CEQ 'fresh-worker-control')
    if ($fresh.Count -ne 1 -or $away.Count -ne 1 -or $fresh[0].role -cne 'Host' -or $away[0].role -cne 'Host' -or
        !$fresh[0].process -or $fresh[0].process -ne $away[0].process -or
        !$fresh[0].tick -or $fresh[0].tick -ge $away[0].tick) {
        throw 'First return lacks ordered Host recovery and away checkpoints'
    }
    $expiry = @($Context.phases | Where-Object signal -CEQ 'b-crash-away')
    $old = @($children | Where-Object role -CEQ 'BClean')[0]
    if ($expiry.Count -ne 1 -or !$expiry[0].peerRetirement -or $expiry[0].peerRetirement.process -ne $old.identity -or
        $expiry[0].peerRetirement.peer -ne $old.peer -or $expiry[0].peerRetirement.admissionSequence -ne $old.admissionSequence) {
        throw 'Peer retirement differs from the completed attempt binding'
    }
    $first.stopDiagnostics.retirementEvidence = Confirm-LiveFirstReturn $first `
        (Get-LiveObservedAdmission $Admissions $first.baselineEpoch) (Get-LiveObservedAdmission $Admissions $old.baselineEpoch) `
        (Get-LiveObservedAdmission $Admissions $originalA.baselineEpoch) $Retirements $Effects $fresh[0].tick $away[0].tick
    $observed = $expiry[0].peerRetirement
    $retired = @($Retirements | Where-Object epoch -EQ $old.baselineEpoch)
    if ($retired.Count -ne 1) { throw 'Peer retirement is missing or duplicated in the completed trace' }
    foreach ($field in 'peer','player','sequence','tick','timeoutSeconds','idleMilliseconds','reason') {
        if ($observed[$field] -cne $retired[0][$field]) { throw 'Peer retirement changed in the completed trace' }
    }
}

function Get-LiveWorkerControlWindow($Context, [string] $Name) {
    $hostProcess = $Context.workerAuthority.process
    $control = @($Context.controls | Where-Object name -CEQ $Name)
    $phase = @($Context.phases | Where-Object signal -CEQ $Name)
    if ($control.Count -ne 1 -or $phase.Count -ne 1 -or
        $control[0].role -cne 'Host' -or $phase[0].role -cne 'Host' -or
        $control[0].attempt -ne 1 -or $phase[0].attempt -ne 1 -or
        $control[0].process -ne $hostProcess -or $phase[0].process -ne $hostProcess -or
        $phase[0].log -cne $Context.workerAuthority.log -or
        !$phase[0].line -or !$control[0].evidenceId -or $control[0].tick -le 0 -or $phase[0].tick -lt $control[0].tick) {
        throw "Worker evidence lacks the matched host control and checkpoint for $Name"
    }
    @{ control=$control[0]; checkpoint=$phase[0] }
}

function Confirm-LiveWorkerInterruption($Context) {
    $fault = $Context.workerInterruption
    $authority = $Context.workerAuthority
    if (!$fault -or !$authority -or !$authority.log -or !$authority.pid -or
        !$fault.hostProcess -or $authority.process -ne $fault.hostProcess) {
        throw 'Worker interruption lacks a completed authority capture for its host'
    }
    $interrupted = Get-LiveWorkerControlWindow $Context 'worker-interrupted'
    $fresh = Get-LiveWorkerControlWindow $Context 'fresh-worker-control'
    if ($fault.evidenceId -cne $interrupted.control.evidenceId -or $fault.controlTick -ne $interrupted.control.tick -or
        $interrupted.control.scope -cne 'armedOwnedWorkerLoss' -or $fresh.control.scope -cne 'recoveryReady' -or
        $fresh.control.tick -le $interrupted.checkpoint.tick) { throw 'Worker interruption control windows do not match the observed order' }
    $target = @($Context.workers | ForEach-Object { $_.record } | Where-Object identity -EQ $fault.process)
    $ready = @($Context.workerLifecycle | Where-Object { $_.kind -ceq 'workerReady' -and $_.workerPid -eq $fault.pid })
    $lost = @($Context.workerLifecycle | Where-Object { $_.kind -ceq 'workerLost' -and $_.workerPid -eq $fault.pid })
    if ($target.Count -ne 1 -or $target[0].pid -ne $fault.pid -or $target[0].hostPid -ne $authority.pid -or !$target[0].exit -or
        $target[0].stop -cne 'host-owned-exit' -or !$target[0].exitedAt -or !$fault.controlStartedUtc -or
        $target[0].exitedAt -clt $fault.controlStartedUtc -or
        $ready.Count -ne 1 -or $lost.Count -ne 1 -or $ready[0].sequence -ge $lost[0].sequence -or
        !$lost[0].incarnation -or $interrupted.control.workerIncarnation -ne $lost[0].incarnation -or
        $ready[0].incarnation -ne $lost[0].incarnation -or $lost[0].failure.kind -cne 'exited' -or
        ($null -ne $lost[0].failure.exitCode -and $lost[0].failure.exitCode -ne $target[0].exit)) {
        throw 'Worker interruption lacks a matching owned exit and producer loss'
    }
    $qualifications = @($authority.exchanges | Where-Object kind -CEQ 'workerQualification')
    if ($qualifications.Count -ne 1) { throw 'Worker interruption needs one native qualification observation' }
    $qualification = $qualifications[0]
    foreach ($key in 'requestId','tick','requestedIncarnation','incarnation','workerPid','sequence') {
        $value = $qualification[$key]
        if (($value -isnot [long] -and $value -isnot [int]) -or $value -le 0) { throw "Worker qualification has an invalid $key" }
    }
    if ($qualification.outcome -cne 'exited' -or $null -ne $qualification.refusal -or
        $null -ne $qualification.failure -or $null -ne $qualification.osErrorKind -or $qualification.workerPid -ne $fault.pid -or
        $qualification.requestedIncarnation -ne $lost[0].incarnation -or $qualification.incarnation -ne $lost[0].incarnation -or
        $qualification.tick -lt $interrupted.control.tick -or $qualification.tick -gt $interrupted.checkpoint.tick -or
        $qualification.sequence -le $ready[0].sequence -or
        ($null -ne $qualification.exitCode -and $qualification.exitCode -ne $target[0].exit)) {
        throw 'Worker interruption qualification differs from the observed exit or interrupted window'
    }
    $exchanges = @($authority.exchanges | Where-Object kind -CEQ 'worker')
    $matched = @($exchanges | Where-Object {
        $_.requestId -eq $qualification.requestId -and $_.incarnation -eq $qualification.requestedIncarnation
    })
    if ($matched.Count -ne 1 -or $matched[0].workerPid -ne $fault.pid -or
        $matched[0].requestTick -ne $qualification.tick -or $matched[0].tick -ne $qualification.tick -or
        $matched[0].sequence -le $ready[0].sequence -or
        $null -ne $matched[0].returnedRequestId -or $null -ne $matched[0].returnedIncarnation -or
        ($matched[0].outcome -cne 'expired' -and !($matched[0].outcome -ceq 'fault' -and
            $matched[0].failure.kind -ceq 'exited' -and
            ($null -eq $matched[0].failure.exitCode -or $matched[0].failure.exitCode -eq $target[0].exit)))) {
        throw 'Worker interruption qualification lacks the exact same-tick non-reply exchange'
    }
    $failedCommit = @($authority.commits | Where-Object tick -EQ $qualification.tick)
    if ($failedCommit.Count -ne 1 -or $failedCommit[0].snapshotStatus -cne 'observed' -or
        !$failedCommit[0].snapshot -or $failedCommit[0].sequence -le $matched[0].sequence -or
        $null -ne $failedCommit[0].requestId -or
        $null -eq $failedCommit[0].beforeXMm -or $failedCommit[0].beforeXMm -ne $failedCommit[0].afterXMm) {
        throw 'Worker interruption lacks an observed no-motion commit at the interrupted tick'
    }
    $replacement = @($Context.workerLifecycle | Where-Object {
        $_.kind -ceq 'workerReady' -and $_.sequence -gt $lost[0].sequence -and $_.incarnation -gt $lost[0].incarnation
    })
    if ($replacement.Count -ne 1 -or $fresh.control.workerIncarnation -ne $replacement[0].incarnation) {
        throw 'Worker interruption needs one observed replacement matching the recovery receipt'
    }
    $next = @($Context.workers | ForEach-Object { $_.record } | Where-Object {
        $_.hostPid -eq $target[0].hostPid -and $_.pid -eq $replacement[0].workerPid -and
        $_.identity -ne $fault.process -and $_.startedAt -cge $target[0].exitedAt
    })
    if ($next.Count -ne 1) { throw 'Worker interruption replacement process was not observed' }
    $shutdown = @($Context.workerLifecycle | Where-Object {
        $_.kind -ceq 'workerShutdown' -and $_.workerPid -eq $next[0].pid -and
        $_.incarnation -eq $replacement[0].incarnation -and $_.sequence -gt $replacement[0].sequence
    })
    if ($shutdown.Count -ne 1 -or $shutdown[0].clean -isnot [bool] -or !$shutdown[0].clean -or
        $next[0].stop -cne 'host-owned-exit' -or $null -eq $next[0].exit -or $next[0].exit -ne 0) {
        throw 'Worker interruption replacement shutdown does not match a normal owned exit'
    }
    $freshCommits = @($authority.commits | Where-Object {
        $_.tick -ge $fresh.control.tick -and $_.tick -le $fresh.checkpoint.tick -and $_.snapshotStatus -ceq 'observed' -and
        $_.snapshot -and $_.requestId -gt 0 -and $null -ne $_.beforeXMm -and $null -ne $_.afterXMm -and $_.beforeXMm -ne $_.afterXMm
    })
    if ($freshCommits.Count -ne 1) { throw 'Worker recovery needs one committed movement in the fresh control window' }
    $move = $freshCommits[0]
    $recovered = @($exchanges | Where-Object {
        $_.requestId -eq $move.requestId -and $_.incarnation -eq $replacement[0].incarnation
    })
    if ($recovered.Count -ne 1 -or $recovered[0].workerPid -ne $next[0].pid -or $recovered[0].outcome -cne 'reply' -or
        $recovered[0].requestTick -ne $move.tick -or $recovered[0].tick -ne $move.tick -or
        $recovered[0].returnedRequestId -ne $move.requestId -or $recovered[0].returnedIncarnation -ne $replacement[0].incarnation -or
        $recovered[0].sequence -le $replacement[0].sequence -or $recovered[0].sequence -ge $shutdown[0].sequence -or
        $recovered[0].sequence -ge $move.sequence) { throw 'Worker recovery movement is not linked to the exact fresh worker reply' }

    $target[0].stop = 'deliberate-interruption'
    $fault.authorityLog = $authority.log
    $fault.requestId = $qualification.requestId
    $fault.requestTick = $qualification.tick
    $fault.qualificationSequence = $qualification.sequence
    $fault.exchangeSequence = $matched[0].sequence
    $fault.interruptedCommitSequence = $failedCommit[0].sequence
    $fault.recoveredRequestId = $recovered[0].requestId
    $fault.recoveredRequestTick = $recovered[0].requestTick
    $fault.recoveredExchangeSequence = $recovered[0].sequence
    $fault.recoveredCommitSequence = $move.sequence
    $fault.lostSequence = $lost[0].sequence
    $fault.incarnation = $lost[0].incarnation
    $fault.replacementSequence = $replacement[0].sequence
    $fault.replacementIncarnation = $replacement[0].incarnation
    $fault.replacementProcess = $next[0].identity
    $fault.replacementShutdownSequence = $shutdown[0].sequence
}

function Confirm-LiveNormalWorkerShutdown($Context) {
    $workers = @($Context.workers | ForEach-Object { $_.record })
    $ready = @($Context.workerLifecycle | Where-Object kind -CEQ 'workerReady')
    $lost = @($Context.workerLifecycle | Where-Object kind -CEQ 'workerLost')
    $stop = @($Context.workerLifecycle | Where-Object kind -CEQ 'workerShutdown')
    if ($workers.Count -ne 1 -or $ready.Count -ne 1 -or $lost.Count -or $stop.Count -ne 1 -or
        $ready[0].workerPid -ne $workers[0].pid -or $stop[0].workerPid -ne $workers[0].pid -or
        !$ready[0].incarnation -or $ready[0].incarnation -ne $stop[0].incarnation -or
        $ready[0].sequence -ge $stop[0].sequence -or $stop[0].clean -isnot [bool] -or !$stop[0].clean -or
        $workers[0].stop -cne 'host-owned-exit' -or $null -eq $workers[0].exit -or $workers[0].exit -ne 0) {
        throw 'Observed worker did not have an ordinary ready and shutdown lifecycle'
    }
}
