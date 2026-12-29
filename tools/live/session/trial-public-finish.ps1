function Test-LiveTrialFinishInteger($Value, [long] $Minimum = 1) {
    ($Value -is [int] -or $Value -is [long]) -and $Value -ge $Minimum
}

function Resolve-LiveTrialPublicFinish {
    param(
        [object[]] $AuthorityRows,
        $RunIdentity,
        [Collections.IDictionary] $HostRecord,
        [string] $Mode,
        [Collections.IDictionary] $RequiredFinal,
        [switch] $RequireClosed
    )

    $leg = switch -CaseSensitive ($Mode) {
        GameplayZero { 'zero' }
        GameplayImpaired { 'impaired' }
        default { throw 'Selected Host finish requires an explicit gameplay mode' }
    }
    $first = $RequiredFinal.FirstTick
    $final = $RequiredFinal.FinalTick
    if (!(Test-LiveTrialFinishInteger $first) -or !(Test-LiveTrialFinishInteger $final) -or
        $final - $first -ne 57) {
        throw 'Selected Host finish requires the reviewed T+57 window'
    }
    if (!(Test-LiveTrialFinishInteger $RunIdentity) -or $HostRecord.role -isnot [string] -or $HostRecord.role -cne 'Host' -or
        !(Test-LiveTrialFinishInteger $HostRecord.identity)) {
        throw 'Selected Host finish lacks the registered Host identity'
    }
    if (!$AuthorityRows.Count) { throw 'Selected Host finish authority rows unavailable' }
    $header = $AuthorityRows[0]
    if ($header -isnot [Collections.IDictionary] -or $header.kind -isnot [string] -or $header.kind -cne 'authorityCapture' -or
        !(Test-LiveTrialFinishInteger $header.schemaVersion) -or $header.schemaVersion -ne 1 -or
        !(Test-LiveTrialFinishInteger $header.runId) -or $header.runId -ne $RunIdentity -or
        !(Test-LiveTrialFinishInteger $header.sessionId) -or $header.sessionId -ne $RunIdentity -or
        !(Test-LiveTrialFinishInteger $header.process) -or $header.process -ne $HostRecord.identity) {
        throw 'Selected Host finish authority header differs from the registered Host'
    }

    $commit = $null
    $terminal = $null
    $footer = $null
    for ($i = 1; $i -lt $AuthorityRows.Count; $i++) {
        $row = $AuthorityRows[$i]
        if ($row -isnot [Collections.IDictionary] -or $row.kind -isnot [string] -or
            !$row.kind -or $row.kind -ceq 'authorityCapture' -or $footer) {
            throw 'Selected Host finish authority framing differs'
        }
        if ($row.kind -ceq 'end') {
            $footer = $row
            continue
        }
        if (!(Test-LiveTrialFinishInteger $row.sequence) -or $row.sequence -ne $i) {
            throw 'Selected Host finish authority sequence differs'
        }
        if ($row.kind -ceq 'laneCommit') {
            if (!(Test-LiveTrialFinishInteger $row.tick)) { throw 'Selected Host laneCommit tick is invalid' }
            if ($row.tick -ne $final) { continue }
            if ($commit) { throw 'Selected Host final laneCommit is repeated' }
            if ($row.snapshotStatus -isnot [string] -or $row.snapshotStatus -cne 'observed' -or $row.snapshot -isnot [Collections.IDictionary] -or
                !$row.snapshot.Count) { throw 'Selected Host final laneCommit lacks an observed snapshot' }
            $commit = $row
        }
        if ($row.kind -ceq 'gameplayTrialEnd') {
            if ($terminal) { throw 'Selected Host finish is repeated' }
            $terminal = $row
        }
    }

    if (!$terminal) { throw 'Selected Host finish row unavailable' }
    if ($terminal.leg -isnot [string] -or $terminal.result -isnot [string] -or $terminal.leg -cne $leg -or !(Test-LiveTrialFinishInteger $terminal.tick 0) -or
        !(Test-LiveTrialFinishInteger $terminal.finalTick) -or $terminal.finalTick -ne $final -or
        $terminal.result -cnotin 'finished','unfinished','refused','lost') {
        throw 'Selected Host finish has malformed or mismatched native fields'
    }
    if ($terminal.result -cne 'finished') { throw "Selected Host finish unavailable: $($terminal.result)" }
    if ($terminal.tick -ne $final) { throw 'Selected Host finish occurred outside the reviewed final tick' }
    if (!$commit -or $commit.sequence -ge $terminal.sequence) {
        throw 'Selected Host finish lacks the preceding same-tick laneCommit'
    }

    if ($RequireClosed -and !$footer) { throw 'Selected Host finish authority footer unavailable' }
    if ($footer) {
        $rowCount = $AuthorityRows.Count - 2
        if ($footer.complete -isnot [bool] -or !$footer.complete -or
            $footer.stopComplete -isnot [bool] -or !$footer.stopComplete -or
            !(Test-LiveTrialFinishInteger $footer.lastTick) -or $footer.lastTick -lt $final) {
            throw 'Selected Host finish authority footer is incomplete'
        }
        foreach ($counter in 'attempted','written','droppedRecords','incompleteTicks','workerTelemetryDrops') {
            $expected = if ($counter -cin 'attempted','written') { $rowCount } else { 0 }
            if (!(Test-LiveTrialFinishInteger $footer[$counter] 0) -or $footer[$counter] -ne $expected) {
                throw 'Selected Host finish authority footer counts differ'
            }
        }
    }

    [ordered]@{
        Kind=$terminal.kind; Run=$header.runId; Session=$header.sessionId
        HostProcess=$header.process; Mode=$Mode; Leg=$terminal.leg
        Tick=$terminal.tick; FinalTick=$terminal.finalTick; Result=$terminal.result
        SourceSequence=$terminal.sequence; LaneCommitSequence=$commit.sequence
        AuthorityClosed=($null -ne $footer)
    }
}

function Read-LiveTrialPublicFinish {
    param([Collections.IDictionary] $Context, [Collections.IDictionary] $RequiredFinal)

    $source = @{
        AuthorityRows=$Context.trialPublicAuthorityRows; RunIdentity=$Context.identity
        HostRecord=$Context.active.Host.record; Mode=$Context.mode; RequiredFinal=$RequiredFinal
    }
    Resolve-LiveTrialPublicFinish @source
}
