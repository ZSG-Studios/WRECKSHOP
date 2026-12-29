#Requires -Version 7.2
# The caller binds these typed values to an independently reviewed terminal run.
function Read-LiveContactPhysicalInt($Value, [string]$Field, [long]$Min = 0, [long]$Max = [long]::MaxValue) {
    if (($Value -isnot [int] -and $Value -isnot [long]) -or $Value -lt $Min -or $Value -gt $Max) {
        throw "Invalid contact physical integer: $Field"
    }
    [long]$Value
}

function Convert-LiveContactPhysicalAuthority {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][Collections.IDictionary]$Binding,
        [Parameter(Mandatory)][Collections.IDictionary]$Journal
    )

    if ($Binding.Role -isnot [string] -or $Binding.Role -cne 'A:1') { throw 'Expected independently bound A:1' }
    foreach ($key in 'Run','Session','HostProcess','Player','BodyId','AnchorTick') {
        $null = Read-LiveContactPhysicalInt $Binding[$key] $key 1
    }
    $anchor = Read-LiveContactPhysicalInt $Binding.AnchorTick 'AnchorTick' 1 ([long]::MaxValue - 110)
    $first = $anchor + 59
    $last = $anchor + 110
    $head = $Journal.Header
    if ($head.kind -isnot [string] -or $head.kind -cne 'authorityCapture' -or
        (Read-LiveContactPhysicalInt $head.schemaVersion 'schemaVersion' 1) -ne 1 -or
        (Read-LiveContactPhysicalInt $head.runId 'runId' 1) -ne $Binding.Run -or
        (Read-LiveContactPhysicalInt $head.sessionId 'sessionId' 1) -ne $Binding.Session -or
        (Read-LiveContactPhysicalInt $head.process 'process' 1) -ne $Binding.HostProcess) {
        throw 'Contact authority header differs from binding'
    }
    $rows = $Journal.Rows
    $footer = $Journal.Footer
    if ($rows -isnot [array] -or !$rows.Count -or $footer.kind -isnot [string] -or $footer.kind -cne 'end' -or
        $footer.complete -isnot [bool] -or !$footer.complete -or
        $footer.stopComplete -isnot [bool] -or !$footer.stopComplete -or
        (Read-LiveContactPhysicalInt $footer.attempted 'attempted') -ne $rows.Count -or
        (Read-LiveContactPhysicalInt $footer.written 'written') -ne $rows.Count) {
        throw 'Contact authority journal is not complete'
    }
    foreach ($key in 'droppedRecords','incompleteTicks','workerTelemetryDrops') {
        if ((Read-LiveContactPhysicalInt $footer[$key] $key) -ne 0) { throw "Contact authority journal has $key" }
    }
    $finalTick = Read-LiveContactPhysicalInt $footer.lastTick 'lastTick' $last
    $stop = $rows[-1]
    if ($stop.kind -isnot [string] -or $stop.kind -cne 'hostStop' -or
        (Read-LiveContactPhysicalInt $stop.tick 'Host stop tick' $last) -ne $finalTick -or
        (Read-LiveContactPhysicalInt $stop.appExitCode 'Host exit code') -ne 0) {
        throw 'Contact authority terminal Host row differs'
    }

    $out = [Collections.Generic.List[object]]::new()
    $refs = [Collections.Generic.List[object]]::new()
    $ordinal = 0L
    $previousX = $null
    foreach ($row in $rows) {
        $ordinal++
        if ((Read-LiveContactPhysicalInt $row.sequence 'sequence' 1) -ne $ordinal) {
            throw "Contact authority sequence differs at $ordinal"
        }
        if ($row.kind -isnot [string] -or !$row.kind) { throw "Missing contact authority kind at $ordinal" }
        if ($row.kind -cne 'laneCommit') { continue }
        $tick = Read-LiveContactPhysicalInt $row.tick 'lane tick' 1
        if ($tick -lt $first -or $tick -gt $last) { continue }
        if ($tick -ne $first + $out.Count) { throw "Contact lane tick missing, duplicate or out of order at $tick" }
        $snap = $row.snapshot
        if ($row.snapshotStatus -isnot [string] -or $row.snapshotStatus -cne 'observed' -or
            $snap -isnot [Collections.IDictionary]) { throw "Canonical contact snapshot unavailable at $tick" }
        if ((Read-LiveContactPhysicalInt $snap.bodyId 'bodyId' 1) -ne $Binding.BodyId -or
            (Read-LiveContactPhysicalInt $snap.owner 'owner' 1) -ne $Binding.Player) {
            throw "Canonical contact body or A:1 owner differs at $tick"
        }
        if ($snap.positionMm -isnot [array] -or $snap.positionMm.Count -ne 3) {
            throw "Canonical contact XYZ unavailable at $tick"
        }
        $xyz = @($snap.positionMm | ForEach-Object {
            [int](Read-LiveContactPhysicalInt $_ 'positionMm' ([int]::MinValue) ([int]::MaxValue))
        })
        $before = Read-LiveContactPhysicalInt $row.beforeXMm 'beforeXMm' ([int]::MinValue) ([int]::MaxValue)
        $after = Read-LiveContactPhysicalInt $row.afterXMm 'afterXMm' ([int]::MinValue) ([int]::MaxValue)
        $hits = Read-LiveContactPhysicalInt $row.contacts 'contacts' 0 ([int]::MaxValue)
        if ($xyz[0] -ne $after -or (Read-LiveContactPhysicalInt $snap.contacts 'snapshot contacts') -ne $hits -or
            ($null -ne $previousX -and $previousX -ne $before)) {
            throw "Canonical contact continuity differs at $tick"
        }
        $previousX = $after
        foreach ($key in 'began','ended','overlapping') {
            if ($row[$key] -isnot [bool]) { throw "Missing typed contact $key at $tick" }
        }
        if (($row.began -and ($row.ended -or !$row.overlapping)) -or ($row.ended -and $row.overlapping)) {
            throw "Contradictory contact edge at $tick"
        }
        $edge = if ($row.began) { 'begin' } elseif ($row.ended) { 'exit' } else { 'none' }
        $source = "authority:$ordinal"
        $out.Add(@{
            Tick=$tick; BodyId=([string]$Binding.BodyId); Owner=$Binding.Role
            Xmm=$xyz[0]; Ymm=$xyz[1]; Zmm=$xyz[2]; Hits=[int]$hits; Inside=$row.overlapping
            Edge=$edge; EdgeRef=if($edge -cne 'none'){$source}else{$null}
        })
        $refs.Add(@{ Tick=$tick; Sequence=$ordinal; SourceRef=$source })
    }
    if ($out.Count -ne 52) { throw "Contact lane window incomplete: $($out.Count) rows" }
    [pscustomobject]@{ Authority=$out.ToArray(); Sources=$refs.ToArray() }
}
