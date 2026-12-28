#Requires -Version 7.2

function Assert-ObservationId($Value, [string] $Field) {
    if ($Value -isnot [string] -or $Value -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9._-]{0,127}\z') {
        throw "Invalid opaque observation ID for $Field"
    }
}

function Assert-ObservationNumber($Value, [string] $Field, [long] $Minimum = 0) {
    if (($Value -isnot [int] -and $Value -isnot [long]) -or $Value -lt $Minimum) {
        throw "Invalid observation integer for $Field"
    }
}

function Assert-ObservationEnvelope($Trace, $Manifest, [string] $Process, [string] $Source) {
    if ($Trace -isnot [System.Collections.IDictionary] -or
        $Trace.runId -cne $Manifest.runId -or $Trace.sessionId -cne $Manifest.sessionId -or
        $Trace.process -cne $Process -or $Trace.rows -isnot [array]) {
        throw "Missing or mismatched $Source trace"
    }
    foreach ($field in 'runId','sessionId','process') { Assert-ObservationId $Trace[$field] "$Source $field" }
    Assert-ObservationNumber $Trace.schemaVersion "$Source schema"
    Assert-ObservationNumber $Trace.droppedRecords "$Source droppedRecords"
    if ($Trace.schemaVersion -ne 1 -or $Trace.droppedRecords -ne 0) {
        throw "Unsupported schema or dropped records in $Source trace"
    }
}

function Copy-ObservationSnapshot($Row, $Trace, [string] $BodyId) {
    if ($Row -isnot [System.Collections.IDictionary] -or $Row.bodyId -cne $BodyId -or
        $Row.positionMm -isnot [array] -or $Row.positionMm.Count -ne 3 -or
        $Row.owner -cnotin 'none','A','B' -or $Row.cueIds -isnot [array]) {
        throw 'Invalid observation snapshot or missing cueIds'
    }
    Assert-ObservationId $Row.bodyId 'body'
    Assert-ObservationId $Row.sample 'sample'
    foreach ($field in 'runId','sessionId','process') {
        if ($field -cin $Row.Keys -and
            ($Row[$field] -isnot [string] -or $Row[$field] -cne $Trace[$field])) {
            throw 'Observation row provenance mismatch'
        }
    }
    foreach ($field in 'tick','revision','contacts') { Assert-ObservationNumber $Row[$field] $field }
    foreach ($axis in $Row.positionMm) { Assert-ObservationNumber $axis 'positionMm' ([long]::MinValue) }
    foreach ($cue in $Row.cueIds) { Assert-ObservationId $cue 'cue' }
    [ordered]@{
        runId = $Trace.runId; sessionId = $Trace.sessionId; process = $Trace.process
        sample = $Row.sample; tick = $Row.tick; bodyId = $Row.bodyId
        positionMm = @($Row.positionMm); owner = $Row.owner
        revision = $Row.revision; contacts = $Row.contacts; cueIds = @($Row.cueIds)
    }
}

function Join-LiveObservation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary] $Manifest,
        [Parameter(Mandatory)][System.Collections.IDictionary] $HostTrace,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]] $ClientTraces,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]] $WorkerTraces,
        [Parameter(Mandatory)][System.Collections.IDictionary] $Expected
    )

    Assert-ObservationNumber $Manifest.schemaVersion 'manifest schema'
    if ($Manifest.schemaVersion -ne 1 -or $Expected.SchemaVersion -ne 1 -or
        $Manifest.scope -cne 'windows-live' -or $Manifest.scope -cne $Expected.Scope -or
        $Expected.Samples -isnot [array] -or !$Expected.Samples.Count) {
        throw 'Unsupported observation scope or missing frozen sample inventory'
    }
    foreach ($field in 'runId','sessionId','bodyId') { Assert-ObservationId $Manifest[$field] $field }

    $clientRoles = [ordered]@{ A='A:1'; B='B:1'; BClean='B:2'; BCrash='B:3' }
    $roles = @('authority') + @($clientRoles.Keys)
    if ($Manifest.processes -isnot [System.Collections.IDictionary] -or
        $Manifest.processes.Count -ne $roles.Count -or
        $Manifest.workers -isnot [System.Collections.IDictionary] -or !$Manifest.workers.Count) {
        throw 'Missing manifest process identities'
    }
    $processes = [ordered]@{}
    $seenProcesses = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($role in $roles) {
        if ($role -cnotin $Manifest.processes.Keys) { throw 'Missing manifest process role' }
        $process = $Manifest.processes[$role]
        Assert-ObservationId $process 'process'
        if (!$seenProcesses.Add($process)) { throw 'Duplicate manifest process identity' }
        $processes[$role] = $process
    }
    foreach ($incarnation in $Manifest.workers.Keys) {
        if ($incarnation -isnot [string] -or $incarnation -cnotmatch '\A[1-9][0-9]*\z') {
            throw 'Invalid manifest worker incarnation'
        }
        $process = $Manifest.workers[$incarnation]
        Assert-ObservationId $process 'worker process'
        if (!$seenProcesses.Add($process)) { throw 'Duplicate manifest process identity' }
    }

    Assert-ObservationEnvelope $HostTrace $Manifest $processes.authority 'authority'
    if ($HostTrace.rows.Count -ne $Expected.Samples.Count -or
        $HostTrace.workerLinks -isnot [array] -or !$HostTrace.workerLinks.Count) {
        throw 'Missing or extra authority samples or missing worker links'
    }
    $authority = [Collections.Generic.List[object]]::new()
    $hostSamples = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $wanted = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    for ($i = 0; $i -lt $Expected.Samples.Count; $i++) {
        $sample = $Expected.Samples[$i]
        $row = Copy-ObservationSnapshot $HostTrace.rows[$i] $HostTrace $Manifest.bodyId
        if ($row.sample -cne $sample.Id -or !$hostSamples.TryAdd($row.sample,$row)) {
            throw 'Authority samples do not match the frozen order'
        }
        foreach ($recipient in $sample.To) {
            if ($recipient -cnotin $clientRoles.Values -or !$wanted.Add("$($sample.Id)/$recipient")) {
                throw 'Invalid or duplicate frozen recipient sample'
            }
        }
        $authority.Add($row)
    }

    $recipients = [Collections.Generic.List[object]]::new()
    $seenRoles = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($client in $ClientTraces) {
        if ($client -isnot [System.Collections.IDictionary] -or
            $client.role -cnotin $clientRoles.Keys -or !$seenRoles.Add($client.role)) {
            throw 'Missing or duplicate client trace role'
        }
        $role = $client.role
        Assert-ObservationEnvelope $client $Manifest $processes[$role] 'client'
        foreach ($value in $client.rows) {
            $row = Copy-ObservationSnapshot $value $client $Manifest.bodyId
            Assert-ObservationId $value.process 'recipient process'
            Assert-ObservationNumber $value.epoch 'recipient epoch' 1
            $recipient = "$($value.recipient):$($value.epoch)"
            $key = "$($row.sample)/$recipient"
            if ($recipient -cne $clientRoles[$role] -or $value.process -cne $client.process -or
                !$wanted.Remove($key)) {
                throw 'Unexpected or duplicate recipient sample'
            }
            if ($row.tick -ne $hostSamples[$row.sample].tick) { throw 'Confirmed tick mismatch' }
            $row['recipient'] = $value.recipient
            $row['epoch'] = $value.epoch
            $recipients.Add($row)
        }
    }
    if ($seenRoles.Count -ne $clientRoles.Count -or $wanted.Count) { throw 'Missing frozen recipient samples or client traces' }

    $workerRows = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $seenWorkers = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($trace in $WorkerTraces) {
        if ($trace -isnot [System.Collections.IDictionary]) { throw 'Invalid worker trace' }
        Assert-ObservationNumber $trace.incarnation 'worker incarnation' 1
        $incarnation = [string]$trace.incarnation
        if ($incarnation -cnotin $Manifest.workers.Keys -or !$seenWorkers.Add($incarnation)) {
            throw 'Unexpected or duplicate worker trace'
        }
        Assert-ObservationEnvelope $trace $Manifest $Manifest.workers[$incarnation] 'worker'
        if (!$trace.rows.Count) { throw 'Missing worker request observations' }
        foreach ($row in $trace.rows) {
            if ($row -isnot [System.Collections.IDictionary]) { throw 'Invalid worker row' }
            Assert-ObservationId $row.requestId 'worker request'
            Assert-ObservationId $row.outcome 'worker outcome'
            Assert-ObservationNumber $row.requestTick 'worker request tick'
            $key = "$incarnation/$($row.requestId)"
            if (!$workerRows.TryAdd($key, @{ row = $row; process = $trace.process })) {
                throw 'Duplicate worker request observation'
            }
        }
    }
    if ($seenWorkers.Count -ne $Manifest.workers.Count) { throw 'Missing declared worker trace' }

    $worker = [Collections.Generic.List[object]]::new()
    foreach ($link in $HostTrace.workerLinks) {
        if ($link -isnot [System.Collections.IDictionary]) { throw 'Invalid host worker link' }
        Assert-ObservationId $link.sample 'worker link sample'
        Assert-ObservationId $link.requestId 'linked request'
        Assert-ObservationNumber $link.tick 'worker link checkpoint tick'
        Assert-ObservationNumber $link.requestTick 'linked request tick'
        Assert-ObservationNumber $link.incarnation 'linked worker incarnation' 1
        $key = "$($link.incarnation)/$($link.requestId)"
        if (!$hostSamples.ContainsKey($link.sample) -or $hostSamples[$link.sample].tick -ne $link.tick -or
            !$workerRows.ContainsKey($key) -or $workerRows[$key].row.requestTick -ne $link.requestTick) {
            throw 'Missing or mismatched worker correlation'
        }
        $observed = $workerRows[$key]
        $worker.Add([ordered]@{
            sample = $link.sample; tick = $link.tick; requestId = $link.requestId
            requestTick = $observed.row.requestTick; incarnation = $link.incarnation
            process = $observed.process; outcome = $observed.row.outcome
        })
        [void]$workerRows.Remove($key)
    }
    if ($workerRows.Count) { throw 'Unmatched worker observations' }

    [ordered]@{
        schemaVersion = $Manifest.schemaVersion; scope = $Manifest.scope
        runId = $Manifest.runId; sessionId = $Manifest.sessionId; bodyId = $Manifest.bodyId
        processes = $processes; droppedRecords = $HostTrace.droppedRecords
        authority = $authority.ToArray(); recipients = $recipients.ToArray(); worker = $worker.ToArray()
    }
}
