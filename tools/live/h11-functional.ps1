#Requires -Version 7.2

# Reviewed QA22 native decoding and PH21 solve primitives. The constants are the frozen QA22 expectations.

$qa21Expected = @{

    StepMetres = 0.010

    ToleranceMetres = 0.001

    MaxAbsMetres = 128

    FixedSeconds = 0.016666666666666666

    Dimensions = @('2d','3d')

}



function Read-QA21Int($Value, [string]$Name, [decimal]$Minimum = 0, [decimal]$Maximum = [long]::MaxValue) {
    if (($Value -isnot [int] -and $Value -isnot [long] -and $Value -isnot [uint32] -and $Value -isnot [uint64]) -or
        $Value -lt $Minimum -or $Value -gt $Maximum) { throw "$Name requires an in-range integer" }
    [decimal]$Value
}

function Read-QA21Number($Value, [string]$Name, [double]$Limit) {
    if ($Value -isnot [double] -and $Value -isnot [single] -and $Value -isnot [decimal] -and
        $Value -isnot [int] -and $Value -isnot [long]) { throw "$Name requires a finite number" }
    $number = [double]$Value
    if (![double]::IsFinite($number) -or [Math]::Abs($number) -gt $Limit) { throw "$Name exceeds finite coordinate or configuration bounds" }
    $number
}

function Assert-QA21Fields($Row, [System.Collections.IDictionary]$Expected, [string]$Name) {
    if ($Row -isnot [System.Collections.IDictionary]) { throw "$Name missing observation" }
    foreach ($field in $Expected.Keys) {
        if (!$Row.Contains($field)) { throw "$Name missing $field" }
        $wanted = $Expected[$field]
        $actual = $Row[$field]
        if ($wanted -is [string] -and $actual -isnot [string] -or
            $wanted -is [bool] -and $actual -isnot [bool]) { throw "$Name wrong type for $field" }
        if ($wanted -is [ValueType] -and $wanted -isnot [bool]) {
            $null = Read-QA21Int $actual "$Name $field" ([long]::MinValue) ([uint64]::MaxValue)
        }
        if ($actual -is [array] -or $actual -is [System.Collections.IDictionary] -or $actual -cne $wanted) {
            throw "$Name differs in $field"
        }
    }
}

function Assert-QA21Order([string]$Name, [object[]]$Offsets) {
    $previous = [decimal]-1
    foreach ($offset in $Offsets) {
        $time = Read-QA21Int $offset "$Name offset"
        if ($time -lt $previous) { throw "$Name phase order reversed" }
        $previous = $time
    }
}

function Read-QA21Probe($Sample, $Context, [string]$Dimension, [string]$Where) {
    $name = "$Where $Dimension"
    Assert-QA21Fields $Sample @{
        Dimension = $Dimension; Context = $Context.Context; Probe = $Context.Probe
        Active = $true; Default = $true; Mode = 'fixed'; ConfiguredSubsteps = 1
    } $name
    if ($Sample.BodyHandle -isnot [array] -or $Sample.BodyHandle.Count -ne 2) { throw "$name missing body handle" }
    for ($i=0; $i -lt 2; $i++) {
        $part = Read-QA21Int $Sample.BodyHandle[$i] "$name body handle" 0 ([uint32]::MaxValue)
        if ($part -ne $Context.BodyHandle[$i]) { throw "$name stale body handle" }
    }
    $seconds = Read-QA21Number $Sample.FixedSeconds "$name fixed seconds" 1
    if ([single]$seconds -ne [single]$qa21Expected.FixedSeconds) {
        throw "$name unexpected fixed timestep"
    }
    $null = Read-QA21Int $Sample.LastReportedSubsteps "$name retained substeps" 0 ([uint64]::MaxValue)
    Read-QA21Number $Sample.XMetres "$name backend X" $qa21Expected.MaxAbsMetres
}

function Convert-QA22JsonValue([System.Text.Json.JsonElement]$Node) {
    switch ($Node.ValueKind.ToString()) {
        'Object' {
            $value = [Collections.Specialized.OrderedDictionary]::new([StringComparer]::Ordinal)
            $unique = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
            foreach ($property in $Node.EnumerateObject()) {
                if (!$unique.Add($property.Name)) { throw "Duplicate JSON key '$($property.Name)'" }
                $value.Add($property.Name, (Convert-QA22JsonValue $property.Value))
            }
            return $value
        }
        'Array' {
            $items = [Collections.Generic.List[object]]::new()
            foreach ($element in $Node.EnumerateArray()) { $items.Add((Convert-QA22JsonValue $element)) }
            return ,$items.ToArray()
        }
        'Number' {
            [long]$signed = 0
            [uint64]$unsigned = 0
            if ($Node.TryGetInt64([ref]$signed)) { return $signed }
            if ($Node.TryGetUInt64([ref]$unsigned)) { return $unsigned }
            $raw = $Node.GetRawText()
            if ($raw -cmatch '\A-?[0-9]+\z') { throw 'JSON integer exceeds lossless 64-bit range' }
            $value = $Node.GetDouble()
            if (![double]::IsFinite($value)) { throw 'JSON number is not finite' }
            return $value
        }
        'String' { return $Node.GetString() }
        'True' { return $true }
        'False' { return $false }
        'Null' { return $null }
        default { throw 'Unrecognized JSON value' }
    }
}

function Read-QA22HostBytes([byte[]]$Bytes, [string]$Digest, $Manifest, [switch]$Updates) {
    $kind = if ($Updates) { 'authorityUpdateCapture' } else { 'authorityCapture' }
    $counter = if ($Updates) { 'update' } else { 'sequence' }
    if (!$Bytes -or $Digest -cnotmatch '\A[0-9A-F]{64}\z' -or
        [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)) -cne $Digest) {
        throw "$kind source digest mismatch"
    }
    $text = [Text.UTF8Encoding]::new($false, $true).GetString($Bytes)
    $reader = [IO.StringReader]::new($text)
    $rows = [Collections.Generic.List[object]]::new()
    $lineNumber = 0
    $header = $null
    $footer = $null
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            $lineNumber++
            if ($null -ne $footer) { throw "$kind has a row after its footer" }
            try {
                $document = [System.Text.Json.JsonDocument]::Parse([string]$line)
                try { $row = Convert-QA22JsonValue $document.RootElement }
                finally { $document.Dispose() }
            } catch { throw "$kind malformed line ${lineNumber}: $($_.Exception.Message)" }
            if ($row -isnot [Collections.IDictionary]) { throw "$kind line $lineNumber must be an object" }
            if ($lineNumber -eq 1) {
                Assert-QA21Fields $row @{
                    kind = $kind; schemaVersion = 1; runId = $Manifest.Run
                    sessionId = $Manifest.Session; process = $Manifest.Roles.Host.Process
                } "$kind header"
                $header = $row
            } elseif ($row.kind -ceq 'end') {
                $footer = $row
            } else {
                Assert-QA21Fields $row @{ $counter = $rows.Count + 1 } "$kind native row $lineNumber"
                if ($row.kind -isnot [string] -or !$row.kind -or ($Updates -and $row.kind -cne 'authorityUpdate')) {
                    throw "$kind unexpected native row kind"
                }
                $rows.Add($row)
            }
        }
    } finally { $reader.Dispose() }
    Assert-QA21Fields $footer @{ attempted = $rows.Count; written = $rows.Count; droppedRecords = 0 } "$kind lossless footer"
    if (!$Updates) {
        Assert-QA21Fields $footer @{
            complete = $true; stopComplete = $true; incompleteTicks = 0; workerTelemetryDrops = 0
        } 'authority native closure'
        $null = Read-QA21Int $footer.lastTick 'authority native lastTick' 1
    }
    @{ Header = $header; Rows = $rows.ToArray(); Footer = $footer }
}

function Copy-QA22Fields($Source, [string[]]$Fields, [string]$Where) {
    $projection = @{}
    foreach ($name in $Fields) {
        if ($Source -isnot [Collections.IDictionary] -or !$Source.Contains($name) -or $null -eq $Source[$name]) {
            throw "$Where missing observed $name"
        }
        $projection[$name] = $Source[$name]
    }
    $projection
}

function Convert-QA22Probe($Sample, [string]$Dimension, [string]$Where) {
    $null = Copy-QA22Fields $Sample @('contextEntity','probeEntity','bodyHandle','xMetres','lastReportedSubsteps') "$Where $Dimension probe"
    # The separately pinned PH17 implementation checks these properties before returning any sample.
    @{
        Dimension = $Dimension; Context = $Sample.contextEntity; Probe = $Sample.probeEntity
        BodyHandle = $Sample.bodyHandle; XMetres = $Sample.xMetres; LastReportedSubsteps = $Sample.lastReportedSubsteps
        Active = $true; Default = $true; Mode = 'fixed'; ConfiguredSubsteps = 1; FixedSeconds = [single]$qa21Expected.FixedSeconds
    }
}

# Consumes already bound original producer fields. Do not populate a missing
# control receipt from an interval or a pause from silence in tick samples.
function Read-H11RoleCapture($Lines,$Manifest,$Spec,[string] $Role) {
    $capture=Read-PerformanceCapture $Lines $Manifest $Spec $Role
    $capture.Identity=@{Run=$Manifest.runId;Session=$Manifest.sessionId;Process=$Spec.process;Role=$Role}
    $capture
}

function Get-H11Clock($Row) {
    $driver=$Row.driver
    $origin=Get-PerformanceInteger $driver.clockOriginNs clockOriginNs
    $sample=Get-PerformanceInteger $driver.sampleNs sampleNs
    $paused=Get-PerformanceInteger $driver.pausedElapsedNs pausedElapsedNs
    $active=$sample-$origin-$paused
    if ($active -lt 0) { throw 'H11 authority clock precedes its active origin.' }
    $units=$active*60D
    $remainder=$units%1000000000D
    $phase=[decimal]::Floor($remainder/60D)
    if ((Get-PerformanceInteger $Row.due due) -ne [decimal]::Floor($units/1000000000D) -or
        (Get-PerformanceInteger $Row.fixedOverstepAfterNs fixedOverstepAfterNs) -ne $phase) {
        throw 'H11 absolute clock or fixed overstep differs.'
    }
    @{Origin=$origin;Sample=$sample;Paused=$paused;Remainder=$remainder}
}

function Assert-H11ProducerIdentity($UpdateHeader,$Authority,$Client,$Control) {
    if ($UpdateHeader.kind -cne 'authorityUpdateCapture' -or (Get-PerformanceInteger $UpdateHeader.schemaVersion schemaVersion) -ne 1 -or
        $Authority.role -cne 'authority' -or $Client.role -cne 'client') { throw 'Original H11 producer identity unavailable.' }
    $run=Get-PerformanceInteger $Control.Run Run
    $session=Get-PerformanceInteger $Control.Session Session
    $hostId=Get-PerformanceInteger $Control.AuthorityProcess AuthorityProcess
    $clientId=Get-PerformanceInteger $Control.ClientProcess ClientProcess
    if ($run -le 0 -or $session -le 0 -or $hostId -le 0 -or $clientId -le 0 -or $hostId -eq $clientId -or
        (Get-PerformanceInteger $UpdateHeader.runId runId) -ne $run -or (Get-PerformanceInteger $UpdateHeader.sessionId sessionId) -ne $session -or
        (Get-PerformanceInteger $UpdateHeader.process process) -ne $hostId -or
        $Authority.Run -ne $run -or $Client.Run -ne $run -or $Authority.Session -ne $session -or $Client.Session -ne $session -or
        $Authority.Process -ne $hostId -or $Client.Process -ne $clientId) {
        throw 'H11 cross-role producer identities differ.'
    }
}

function Assert-H11FixedVisits($Row,$TickRows,$SolveContexts,$PreviousProbe) {
    $visits=$Row.committedAfter-$Row.committedBefore
    if ($Row.fixedPhases -isnot [array] -or $Row.fixedPhases.Count -ne $visits) { throw 'H11 per-tick fixed phases unavailable.' }
    Assert-QA21Order 'H11 update' @(
        $Row.receiveEndOffsetNs, $Row.fixedBeforeOffsetNs, $Row.fixedAfterOffsetNs,
        $Row.sendEndOffsetNs, $Row.updateEndOffsetNs
    )
    if ($Row.probeArmed -isnot [bool] -or !$Row.probeArmed) { throw 'H11 solve probes unavailable.' }
    # Bind the whole update, including updates with no FixedMain visits.
    foreach ($space in $qa21Expected.Dimensions) {
        $point=Convert-QA22Probe $Row["probeBefore$space"] $space 'H11 update start'
        $x=Read-QA21Probe $point $SolveContexts[$space] $space 'H11 update start'
        if ($PreviousProbe.ContainsKey($space) -and $PreviousProbe[$space] -ne $x) {
            throw "H11 $space moved between updates."
        }
        $PreviousProbe[$space]=$x
    }
    $last=Get-PerformanceInteger $Row.fixedBeforeOffsetNs fixedBeforeOffsetNs
    for ($i=0; $i -lt $visits; $i++) {
        $phase=$Row.fixedPhases[$i]
        $tick=$Row.committedBefore+$i+1
        if ((Get-PerformanceInteger $phase.visit visit) -ne $i+1 -or
            (Get-PerformanceInteger $phase.tick tick) -ne $tick -or
            (Get-PerformanceInteger $phase.timelineTick timelineTick) -ne (($Row.timelineBefore+$i+1)%4294967296D)) {
            throw 'H11 fixed phase source identity differs.'
        }
        foreach($field in 'beginOffsetNs','collectEndOffsetNs','prepareEndOffsetNs','exchangeEndOffsetNs','decideEndOffsetNs',
            'simulateEndOffsetNs','writeback2dEndOffsetNs','step3dEndOffsetNs','writeback3dEndOffsetNs','finishEndOffsetNs',
            'publishEndOffsetNs','endOffsetNs') {
            $value=Get-PerformanceInteger $phase[$field] $field
            if ($value -lt $last) { throw 'H11 fixed phase order differs.' }
            $last=$value
        }
        $probeOffsets=@(
            $phase.simulateEndOffsetNs, $phase.probeBefore2d.offsetNs, $phase.probeAfter2d.offsetNs,
            $phase.writeback2dEndOffsetNs, $phase.probeBefore3d.offsetNs, $phase.probeAfter3d.offsetNs,
            $phase.step3dEndOffsetNs, $phase.writeback3dEndOffsetNs
        )
        Assert-QA21Order "H11 tick $tick solve bracket" $probeOffsets
        foreach($space in $qa21Expected.Dimensions){
            $where="H11 tick $tick $space"
            $before=Convert-QA22Probe $phase["probeBefore$space"].sample $space $where
            $after=Convert-QA22Probe $phase["probeAfter$space"].sample $space $where
            $initial=Read-QA21Probe $before $SolveContexts[$space] $space "$where before"
            $final=Read-QA21Probe $after $SolveContexts[$space] $space "$where after"
            if ($PreviousProbe.ContainsKey($space) -and $initial -ne $PreviousProbe[$space]) {
                throw "$where moved outside the solve bracket."
            }
            if ([Math]::Abs(($final-$initial)-$qa21Expected.StepMetres) -gt $qa21Expected.ToleranceMetres) {
                throw "$where displacement is not one fixed integration."
            }
            if ($after.LastReportedSubsteps -ne 1) { throw "H11 $space solve count differs." }
            $PreviousProbe[$space]=$final
        }
        $record=$TickRows[[long]$tick]
        if (!$record -or (Get-PerformanceInteger $record.completed completed) -ne $tick -or
            (Get-PerformanceInteger $record.scheduled scheduled) -ne $Row.due -or
            (Get-PerformanceInteger $record.debt debt) -ne ($Row.due-$tick)) {
            throw 'H11 original tick recorder disagrees with the authority driver.'
        }
    }
    foreach ($space in $qa21Expected.Dimensions) {
        $point=Convert-QA22Probe $Row["probeAfter$space"] $space 'H11 update end'
        $x=Read-QA21Probe $point $SolveContexts[$space] $space 'H11 update end'
        if ($PreviousProbe[$space] -ne $x) { throw "H11 $space moved outside the final solve bracket." }
    }
    if ($last -gt (Get-PerformanceInteger $Row.fixedAfterOffsetNs fixedAfterOffsetNs) -or
        $Row.fixedAfterOffsetNs -gt (Get-PerformanceInteger $Row.updateEndOffsetNs updateEndOffsetNs)) {
        throw 'H11 fixed phase order differs.'
    }
}

# EN67 records these event stamps in the authority update capture's Sink clock.
# Compare only elapsed durations with the independent Time<Real> driver clock.
function Confirm-H11Hold($Updates,$Stall,$OriginalUpdates) {
    $holds=@($OriginalUpdates | Where-Object { $_.Contains('h11Hold') })
    if ($holds.Count -ne 1 -or ![object]::ReferenceEquals($holds[0],$Stall)) {
        throw 'Expected exactly one EN67 hold on the independently designated H11 update.'
    }
    $hold=$Stall.h11Hold
    if ($hold -isnot [Collections.IDictionary]) { throw 'Original EN67 hold object unavailable.' }
    $anchor=Get-PerformanceInteger $hold.anchorNs anchorNs
    $start=Get-PerformanceInteger $Stall.startNs startNs
    $began=Get-PerformanceInteger $hold.beganNs beganNs
    $resumed=Get-PerformanceInteger $hold.resumedNs resumedNs
    $end=$start+(Get-PerformanceInteger $Stall.updateEndOffsetNs updateEndOffsetNs)
    $wait=$resumed-$began
    if ($anchor -gt $start -or $start -gt $began -or $resumed -gt $end -or $wait -lt 1000000000D) {
        throw 'Original EN67 hold order or elapsed wait differs.'
    }
    $fixedStart=$start+(Get-PerformanceInteger $Stall.fixedBeforeOffsetNs fixedBeforeOffsetNs)
    if ($resumed -gt $fixedStart) { throw 'Original EN67 hold resumes after fixed processing starts.' }
    if ($resumed -gt $start+(Get-PerformanceInteger $Stall.receiveEndOffsetNs receiveEndOffsetNs)) {
        throw 'Original EN67 hold resumes after receive completed.'
    }
    $residual=$resumed-$anchor-1000000000D
    $advance=(Get-PerformanceInteger $Updates[2].driver.sampleNs sampleNs)-
        (Get-PerformanceInteger $Stall.driver.sampleNs sampleNs)
    if ($advance -lt $residual) { throw 'Next H11 driver sample omits real hold residual time.' }
    @{ WaitNs=$wait; ResidualNs=$residual; NextAdvanceNs=$advance }
}

function Confirm-H11RoleWindow($Updates,$AuthorityCapture,$ClientCapture,$UpdateHeader,$Control,$SolveContexts,$OriginalUpdates=$Updates) {
    if ($Updates -isnot [array] -or $Updates.Count -lt 3 -or !$AuthorityCapture.finished -or $AuthorityCapture.droppedRecords -ne 0 -or !$ClientCapture.finished -or
        $ClientCapture.droppedRecords -ne 0 -or $Control -isnot [Collections.IDictionary] -or
        $Control.ObservationRef -isnot [string] -or [string]::IsNullOrWhiteSpace($Control.ObservationRef)) {
        throw 'Original H11 control or complete client capture unavailable.'
    }
    Assert-H11ProducerIdentity $UpdateHeader $AuthorityCapture.Identity $ClientCapture.Identity $Control
    $tickRows=@{}
    foreach($row in $AuthorityCapture.samples){
        $id=[long](Get-PerformanceInteger $row.tick tick)
        if($tickRows.ContainsKey($id)){throw 'Duplicate original tick identity.'}
        $tickRows[$id]=$row
    }
    $last=$null
    $firstClock=$null
    $previousProbe=@{}
    foreach ($row in $Updates) {
        $d=$row.driver
        if ($row.kind -cne 'authorityUpdate' -or $d -isnot [Collections.IDictionary] -or
            $d.sessionPhase -cne 'Open' -or $d.paused -isnot [bool]) { throw 'Original driver samples unavailable.' }
        foreach ($field in 'update','due','committedBefore','committedAfter','fixedStarted','fixedFinished','timelineBefore','timelineAfter') {
            $null=Get-PerformanceInteger $row[$field] $field
        }
        $clock=Get-H11Clock $row
        if (!$firstClock) { $firstClock=$clock }
        if ($d.sessionMode -cne 'Shared' -or $d.paused -or (Get-PerformanceInteger $d.sharedEndpoints sharedEndpoints) -le 0 -or
            $clock.Origin -ne $firstClock.Origin -or $clock.Paused -ne $firstClock.Paused) {
            throw 'H11 shared driver mode or pause differs.'
        }
        $visits=Get-PerformanceInteger $d.admittedVisits admittedVisits
        $committed=$row.committedAfter-$row.committedBefore
        $timeline=($row.timelineAfter-$row.timelineBefore+4294967296L)%4294967296L
        if ($row.timelineBefore -gt [uint32]::MaxValue -or $row.timelineAfter -gt [uint32]::MaxValue -or
            $timeline -ne $committed) { throw 'H11 Lightyear visits and commits disagree.' }
        if ($committed -lt 0 -or $row.committedAfter -gt $row.due -or
            $committed -ne $visits -or $visits -ne $row.fixedStarted -or $visits -ne $row.fixedFinished) {
            throw 'H11 clock debt or fixed visits do not reconcile.'
        }
        if ($visits -ne [Math]::Min(8D, ([decimal]$row.due-$row.committedBefore))) {
            throw 'H11 shared driver admission differs from the eight-tick cap.'
        }
        if ($last -and ($row.update -ne ($last.update+1) -or $row.committedBefore -ne $last.committedAfter -or
            $row.timelineBefore -ne $last.timelineAfter -or $clock.Sample -lt $last.driver.sampleNs -or $row.due -lt $last.due -or
            (Get-PerformanceInteger $row.fixedOverstepBeforeNs fixedOverstepBeforeNs) -ne $last.fixedOverstepAfterNs)) {
            throw 'H11 original authority updates are discontinuous.'
        }
        Assert-H11FixedVisits $row $tickRows $SolveContexts $previousProbe
        $last=$row
    }
    $start=$Updates[0]
    $stall=$Updates[1]
    $tail=$Updates[-1]
    if ($stall.update -ne (Get-PerformanceInteger $Control.StallUpdate StallUpdate) -or
        $start.due -ne $start.committedAfter -or $firstClock.Remainder -ne 0 -or $stall.driver.paused -or $start.driver.paused -or
        $stall.driver.pausedElapsedNs -ne $start.driver.pausedElapsedNs -or
        $stall.driver.sampleNs-$start.driver.sampleNs -ne 1000000000L -or $stall.due-$start.due -ne 60 -or
        $stall.committedAfter -ge $stall.due -or $tail.committedAfter -ne $tail.due) {
        throw 'Original one-second H11 stall and debt repayment unavailable.'
    }
    $timing=Confirm-H11Hold $Updates $stall $OriginalUpdates
    $frameId=Get-PerformanceInteger $Control.ClientFrame ClientFrame
    $confirmed=Get-PerformanceInteger $Control.ConfirmedTick ConfirmedTick
    $frames=@($ClientCapture.samples | Where-Object { $_.frame -eq $frameId })
    if ($frames.Count -ne 1 -or (Get-PerformanceInteger $frames[0].confirmedTick confirmedTick) -ne $confirmed) {
        throw 'Original affected H11 client frame unavailable.'
    }
    $extraction=$Control.ClientExtraction
    if ($extraction -isnot [Collections.IDictionary] -or $extraction.Status -isnot [string] -or
        $extraction.Status -cne 'queued' -or $extraction.SourceRef -isnot [string] -or
        [string]::IsNullOrWhiteSpace($extraction.SourceRef) -or $extraction.SourceRef -ieq $Control.ObservationRef -or
        (Get-PerformanceInteger $extraction.Process extractionProcess) -ne $ClientCapture.Identity.Process -or
        (Get-PerformanceInteger $extraction.Pf1Frame pf1Frame) -ne $frameId -or
        (Get-PerformanceInteger $extraction.ConfirmedTick extractionConfirmedTick) -ne $confirmed -or
        (Get-PerformanceInteger $extraction.Epoch extractionEpoch) -ne (Get-PerformanceInteger $frames[0].epoch frameEpoch)) {
        throw 'Original H11 frame and render-extraction association unavailable.'
    }
    $null=Get-PerformanceInteger $extraction.BevyFrame bevyFrame
    @{ Owed=60; CatchupArrivals=$tail.due-$stall.due; FinalDebt=$tail.due-$tail.committedAfter; Hold=$timing }
}

# Use the existing strict public decoder to bind the whole original update stream
# to its approved digest and account for completion before selecting a window.
function Confirm-H11ClosedRoleWindow([byte[]]$UpdateBytes,[string]$UpdateSha256,$AuthorityCapture,
        $ClientCapture,$UpdateHeader,$Control,$SolveContexts,$Correlation) {
    $manifest=@{Run=$Control.Run;Session=$Control.Session;Roles=@{Host=@{Process=$Control.AuthorityProcess}}}
    $source=Read-QA22HostBytes $UpdateBytes $UpdateSha256 $manifest -Updates
    if ($null -ne $UpdateHeader) {
        Assert-H11ProducerIdentity $UpdateHeader $AuthorityCapture.Identity $ClientCapture.Identity $Control
    }
    $UpdateHeader=$source.Header
    Assert-H11ProducerIdentity $UpdateHeader $AuthorityCapture.Identity $ClientCapture.Identity $Control
    $original=$source.Rows
    $ordinal=Get-PerformanceInteger $Control.StallUpdate StallUpdate
    if ($ordinal -lt 2 -or $ordinal -ge $original.Count) { throw 'Original H11 recovery window unavailable.' }
    $start=[int]$ordinal-2
    $end=$start+2
    while ($end -lt $original.Count -and (Get-PerformanceInteger $original[$end].due due) -ne
            (Get-PerformanceInteger $original[$end].committedAfter committedAfter)) {
        $end++
    }
    if ($end -eq $original.Count) { throw 'Original H11 recovery window unavailable.' }
    $result=Confirm-H11RoleWindow $original[$start..$end] $AuthorityCapture $ClientCapture $UpdateHeader $Control $SolveContexts $original
    if ($null -ne $Correlation) {
        $result.Occurrence=Assert-H11Occurrence $original $ClientCapture $Correlation.Lines $Correlation.ExtractionLines $Control $Correlation.Witness $Correlation.BoundSources
    }
    $result
}

function Confirm-H11SoloPause($Pause,$Resume) {
    foreach($row in $Pause,$Resume){
        $d=$row.driver
        if ($row.kind -cne 'authorityUpdate' -or $d.sessionMode -cne 'Solo' -or $d.sessionPhase -cne 'Open' -or
            $d.paused -isnot [bool] -or (Get-PerformanceInteger $d.sharedEndpoints sharedEndpoints) -ne 0) {
            throw 'Original solo pause and resume observations unavailable.'
        }
        foreach($field in 'sampleNs','pausedElapsedNs','clockOriginNs'){
            $null=Get-PerformanceInteger $d[$field] $field
        }
        foreach($field in 'due','fixedOverstepAfterNs'){
            $null=Get-PerformanceInteger $row[$field] $field
        }
    }
    $null=Get-H11Clock $Pause
    $null=Get-H11Clock $Resume
    foreach ($field in 'committedBefore','committedAfter','timelineBefore','timelineAfter','fixedStarted','fixedFinished') {
        $null=Get-PerformanceInteger $Pause[$field] $field
    }
    if ((Get-PerformanceInteger $Pause.driver.admittedVisits admittedVisits) -ne 0 -or
        $Pause.fixedStarted -ne 0 -or $Pause.fixedFinished -ne 0 -or
        $Pause.committedAfter -ne $Pause.committedBefore -or $Pause.timelineAfter -ne $Pause.timelineBefore -or
        (Get-PerformanceInteger $Resume.committedBefore committedBefore) -ne $Pause.committedAfter -or
        (Get-PerformanceInteger $Resume.timelineBefore timelineBefore) -ne $Pause.timelineAfter) {
        throw 'H11 solo pause advanced simulation.'
    }
    if (!$Pause.driver.paused -or $Resume.driver.paused -or $Pause.driver.clockOriginNs -ne $Resume.driver.clockOriginNs -or
        $Resume.driver.sampleNs -le $Pause.driver.sampleNs -or
        $Resume.driver.sampleNs-$Pause.driver.sampleNs -ne $Resume.driver.pausedElapsedNs-$Pause.driver.pausedElapsedNs -or
        $Pause.due -ne $Resume.due -or $Pause.fixedOverstepAfterNs -ne $Resume.fixedOverstepAfterNs) {
        throw 'H11 solo pause owed ticks or changed the fractional carry.'
    }
    @{ Owed=0; PausedNs=$Resume.driver.sampleNs-$Pause.driver.sampleNs }
}

# Read-PerformanceCapture already proves exact gap and footer accounting.
# A reported lost range invalidates the affected observation window.
function Confirm-H11PressureGap($Capture,$FirstSequence,$LastSequence) {
    $first=Get-PerformanceInteger $FirstSequence FirstSequence
    $last=Get-PerformanceInteger $LastSequence LastSequence
    if (!$Capture.finished -or $first -le 0 -or $last -lt $first -or
        @($Capture.gaps | Where-Object { $_.firstSequence -le $last -and $_.lastSequence -ge $first }).Count -eq 0) {
        throw 'Original bounded-pressure capture has no reconciled affected gap.'
    }
    @{ Window='Unavailable'; DroppedRecords=$Capture.droppedRecords }
}

# Correlation uses the same admitted PF1 lines for the Host/solve verdict and SH47 join.
# The caller supplies independent designation and same-domain source bindings.
function Confirm-H11CorrelatedRoleWindow([byte[]]$UpdateBytes,[string]$UpdateSha256,$AuthorityCapture,
        $ClientLines,$ExtractionLines,$UpdateHeader,$Control,$SolveContexts,$Witness,$BoundSources) {
    $client=Read-H11RoleCapture $ClientLines @{runId=$Control.Run;sessionId=$Control.Session} @{process=$Control.ClientProcess} client
    $correlation=@{Lines=$ClientLines;ExtractionLines=$ExtractionLines;Witness=$Witness;BoundSources=$BoundSources}
    Confirm-H11ClosedRoleWindow $UpdateBytes $UpdateSha256 $AuthorityCapture $client $UpdateHeader $Control $SolveContexts $correlation
}

# The reviewer establishes origin and a common clock domain before supplying closed public bytes.
function Confirm-H11BoundPublicEvidence($Sources,$Control,$SolveContexts,$Witness,$BoundSources) {
    if ($Sources -isnot [Collections.IDictionary] -or $Control -isnot [Collections.IDictionary] -or
        $BoundSources -isnot [Collections.IDictionary] -or $Witness -isnot [Collections.IDictionary] -or
        $Witness['SourceDigests'] -isnot [Collections.IDictionary]) {
        throw 'Missing independently bound H11 public evidence.'
    }

    $lines = @{}
    $receipts = @{}
    $refs = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($name in 'Update','Authority','Client','Extraction') {
        $stream = $Sources[$name]
        $refKey = $name + 'Ref'
        if ($stream -isnot [Collections.IDictionary]) { throw "Missing H11 $name source." }
        $bytes = $stream['Bytes']
        $digest = $Witness.SourceDigests[$name]
        $sourceRef = $stream['SourceRef']
        if ($bytes -isnot [byte[]] -or !$bytes.Length -or $digest -isnot [string] -or
            $digest -cnotmatch '\A[0-9A-F]{64}\z' -or $sourceRef -isnot [string] -or
            [string]::IsNullOrWhiteSpace($sourceRef) -or !$refs.Add($sourceRef) -or
            $BoundSources[$refKey] -isnot [string] -or $sourceRef -cne $BoundSources[$refKey] -or
            $Witness[$refKey] -isnot [string] -or $sourceRef -cne $Witness[$refKey]) {
            throw "Missing or inconsistent H11 $name source binding."
        }
        $receipts[$name] = @{ SourceRef = $sourceRef; Sha256 = $digest }
        if ($name -ceq 'Update') { continue }
        if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) -cne $digest) {
            throw "H11 $name source digest mismatch."
        }
        $reader = [IO.StringReader]::new([Text.UTF8Encoding]::new($false, $true).GetString($bytes))
        $records = [Collections.Generic.List[string]]::new()
        try {
            while ($null -ne ($line = $reader.ReadLine())) { $records.Add($line) }
        } finally { $reader.Dispose() }
        $lines[$name] = $records.ToArray()
    }

    $manifest = @{runId=$Control.Run;sessionId=$Control.Session}
    $authority = Read-H11RoleCapture $lines.Authority $manifest @{process=$Control.AuthorityProcess} authority
    $result = Confirm-H11CorrelatedRoleWindow $Sources['Update']['Bytes'] $receipts.Update.Sha256 $authority `
        $lines.Client $lines.Extraction $null $Control $SolveContexts $Witness $BoundSources
    $result.SourceReceipts = $receipts
    $result
}

# Caller passes independently bound, complete originals and the external event selected by ObservationRef.
function Assert-H11Occurrence($Updates,$Client,$Lines,$ExtractionLines,$Control,$Witness,$BoundSources) {
    if ($BoundSources -isnot [Collections.IDictionary] -or $Witness -isnot [Collections.IDictionary]) {
        throw 'Missing independently established H11 clock domain or source bindings.'
    }
    $x=$Control.ClientExtraction
    foreach($name in 'Run','Session','AuthorityProcess','ClientProcess','StallUpdate','ClientFrame','ConfirmedTick'){
        if((Get-PerformanceInteger $Control[$name] $name) -ne (Get-PerformanceInteger $Witness[$name] $name)){throw 'Foreign event'}
    }
    foreach($name in 'ObservationRef','DomainRef','ExtractionRef','UpdateRef','ClientRef'){
        if($Witness[$name] -isnot [string] -or [string]::IsNullOrWhiteSpace($Witness[$name])){throw 'Missing external binding'}
    }
    foreach($key in 'DomainRef','UpdateRef','ClientRef','ExtractionRef','ObservationRef'){
        if($BoundSources[$key] -isnot [string] -or $BoundSources[$key] -cne $Witness[$key]){throw 'Foreign source'}
    }
    if($Control.ObservationRef -cne $Witness.ObservationRef -or $x.SourceRef -cne $Witness.ExtractionRef){throw 'Foreign source'}
    $u=$Updates[[int]$Control.StallUpdate-1]
    $markers=@($Updates | Where-Object { $_.Contains('h11BeginQpc') -or $_.Contains('h11ResumeQpc') })
    if ($markers.Count -ne 1 -or ![object]::ReferenceEquals($markers[0],$u)) {
        throw 'Expected one QPC bracket on the designated original H11 update.'
    }
    if(!$client.finished -or $client.droppedRecords){throw 'Incomplete PF1'}
    $frame=@($client.samples|Where-Object frame -eq $Control.ClientFrame)
    if($frame.Count -ne 1 -or $frame[0].sequence -ne (Get-PerformanceInteger $Witness.FrameSequence frameSeq)){throw 'Wrong frame sequence'}
    $f=$frame[0]
    $prior=$null
    foreach($line in $Lines){
        $item=ConvertFrom-Json -InputObject $line -AsHashtable
        if($item['sequence'] -eq $f.sequence){break}
        if($item.kind -ceq 'link' -and $item.phase -ceq 'clientConfirmed'){$prior=$item}
    }
    if(!$prior -or $prior.sequence -ne (Get-PerformanceInteger $Witness.ConfirmationSequence confirmationSeq) -or
       (Get-PerformanceInteger $prior.tick confirmationTick) -ne $f.confirmedTick -or (Get-PerformanceInteger $prior.epoch confirmationEpoch) -ne $f.epoch -or $f.confirmedTick -ne $Control.ConfirmedTick -or
       $x.Pf1Frame -ne $f.frame -or $x.Epoch -ne $f.epoch -or $x.ConfirmedTick -ne $f.confirmedTick -or
       $x.Process -ne $Control.ClientProcess -or $x.Status -cne 'queued'){throw 'Unmatched confirmation'}
    $appliedFrame=Get-PerformanceInteger $prior.frame confirmationFrame
    if ($appliedFrame -lt 1 -or $appliedFrame -gt $f.frame) { throw 'Unmatched confirmation frame' }
    # The Host sleeps before this update's fixed loop. A client sample inside
    # that bracket can show an older tick, never a tick committed after resume.
    if ($f.confirmedTick -gt $u.committedBefore) { throw 'Confirmation exceeds pre-hold Host commit' }
    $i=Get-PerformanceInteger $Witness.ExtractionLine line
    if($i -lt 1 -or $i -gt $ExtractionLines.Count){throw 'Missing extraction line'}
    $line=$ExtractionLines[[int]$i-1]
    if($line -cnotmatch '^client_render_extraction bevy_frame=(\d+) screen=Movement epoch=Some\((\d+)\) confirmed_tick=Some\((\d+)\) .* pf1_frame=Some\((\d+)\) pf1_status=queued h11_extract_qpc=(\d+)$' -or
        [uint64]$Matches[1] -ne $x.BevyFrame -or [uint64]$Matches[2] -ne $f.epoch -or [uint64]$Matches[3] -ne $f.confirmedTick -or
        [uint64]$Matches[4] -ne $f.frame){throw 'Unmatched native extraction'}
    $extract=[long]$Matches[5]
    $begin=Get-PerformanceInteger $u.h11BeginQpc begin
    $resume=Get-PerformanceInteger $u.h11ResumeQpc resume
    $confirm=Get-PerformanceInteger $prior.h11Qpc confirmation
    $sample=Get-PerformanceInteger $f.h11Qpc frame
    if($begin -le 0 -or $confirm -le 0 -or $confirm -gt $sample -or $sample -le $begin -or $sample -ge $resume -or
        $sample -gt $extract){throw 'PF1 outside observed hold or reversed client observations'}
    # An earlier confirmation may remain visible. Report other points separately.
    @{ConfirmationInside=($confirm -gt $begin -and $confirm -lt $resume);ExtractionInside=($extract -lt $resume)}
}
