#Requires -Version 7.2

function Test-LiveTrialOccurrenceNumber($Value, [long] $Minimum=1) {
    ($Value -is [int] -or $Value -is [long]) -and $Value -ge $Minimum
}

function Read-LiveTrialLocalOccurrenceEvidence($Client, [string] $Leg) {
    $occurrence = '\Aclient_trial_occurrence event=([0-9]+) epoch=([0-9]+) sequence=([0-9]+) target_tick=([0-9]+) formation_ref=([0-9]+) occurrence_ref=([0-9]+) kind=(original|retry) completion_ordinal=(?:Some\(([0-9]+)\)|None) result=(appended|not_appended|unknown)\z'
    $terminal = '\Aclient_trial_source_end segment_tick=([0-9]+) mode=(authored|passive) ledger=observed app_exit_ok=(true|false) pf1_closed=(Some\(true\)|Some\(false\)|None) formations=([0-9]+) occurrences=([0-9]+) pending=([0-9]+) not_appended=([0-9]+) missing_formations=([0-9]+) unsubmitted_originals=([0-9]+) unmatched_rows=([0-9]+) formation_failures=([0-9]+) unavailable_pairs=([0-9]+) unmatched_completions=([0-9]+) locally_accounted=(true|false)\z'
    $rows = [Collections.Generic.List[object]]::new()
    $result = $null
    for ($i=0; $i -lt $Client.Lines.Count; $i++) {
        $line = $Client.Lines[$i]
        if ($line.StartsWith('client_trial_occurrence ',[StringComparison]::Ordinal)) {
            if ($result -or $line -cnotmatch $occurrence) { throw 'Malformed or late local occurrence row' }
            $rows.Add(@{ Event=[long]$Matches[1]; Epoch=[long]$Matches[2]; Sequence=[long]$Matches[3]; Target=[long]$Matches[4]
                FormationRef=[long]$Matches[5]; OccurrenceRef=[long]$Matches[6]; Kind=$Matches[7]
                CompletionOrdinal=if ($Matches[8]) { [long]$Matches[8] }; Outcome=$Matches[9]; SourceLine=$i+1 })
        } elseif ($line.StartsWith('client_trial_source_end ',[StringComparison]::Ordinal)) {
            if ($result) { throw 'Repeated local terminal row' }
            if ($line -cmatch $terminal) {
                $losses = [bool]@(9..14 | Where-Object { [long]$Matches[$_] -ne 0 }).Count
                $result = @{ Run=$Client.Run;Session=$Client.Session;Process=$Client.Process;Leg=$Leg
                    SegmentAnchorTick=[long]$Matches[1];Mode=$Matches[2];AppComplete=($Matches[3] -ceq 'true')
                    CaptureDrained=($Matches[4] -ceq 'Some(true)');Formations=[long]$Matches[5];Occurrences=[long]$Matches[6]
                    Pending=[long]$Matches[7];NotAppended=[long]$Matches[8];Losses=[int]$losses
                    Accounted=($Matches[15] -ceq 'true');SourceLine=$i+1;Rows=$rows.ToArray() }
            } elseif ($line -cmatch '\Aclient_trial_source_end segment_tick=[0-9]+ mode=(authored|passive) ledger=unavailable app_exit_ok=(true|false) pf1_closed=(Some\(true\)|Some\(false\)|None)\z') {
                $result = @{Unavailable=$true}
            } else { throw 'Malformed local terminal row' }
        }
    }
    if ($result -and !$result.Unavailable) { $result }
}

# Witness contains independently bound public observations, with original line
# and journal sequence coordinates. This checker does not construct producer rows.
function Assert-LiveTrialOccurrenceClosure {
    param($Projection, [object[]] $AuthorityCapture, $ClientA, $ClientB, $Identity,
        [long] $SegmentAnchorTick, $Witness)

    $final = $SegmentAnchorTick+57
    if ($Projection.Scope -cne 'public-row-projection-only' -or $Projection.FinalTick -ne $final -or
        $Projection.Leg -cnotin 'zero','impaired') { throw 'Unexpected supplemental projection or final tick' }
    $authored = Read-LiveTrialLocalOccurrenceEvidence $ClientA $Projection.Leg
    $passive = Read-LiveTrialLocalOccurrenceEvidence $ClientB $Projection.Leg
    if (!$Witness -or !$authored -or !$passive -or !$Witness.HostFinish) {
        return @{Status='unavailable';Reason='Missing selected terminal or local occurrence evidence'}
    }
    foreach ($binding in @(@($authored,$ClientA),@($passive,$ClientB))) {
        $local,$client=$binding
        if ($local.Run -ne $Identity.Run -or $local.Session -ne $Identity.Session -or
            $local.Process -ne $client.Process -or $local.Leg -cne $Projection.Leg -or
            $local.SegmentAnchorTick -ne $SegmentAnchorTick) { throw 'Local selected closure identity differs' }
        if ($local.AppComplete -isnot [bool] -or !$local.AppComplete -or
            $local.CaptureDrained -isnot [bool] -or !$local.CaptureDrained -or
            $local.Accounted -isnot [bool] -or !$local.Accounted -or
            !(Test-LiveTrialOccurrenceNumber $local.Pending 0) -or $local.Pending -ne 0 -or
            !(Test-LiveTrialOccurrenceNumber $local.Losses 0) -or $local.Losses -ne 0 -or
            !(Test-LiveTrialOccurrenceNumber $local.SourceLine) -or $local.SourceLine -gt $client.Lines.Count) {
            return @{Status='unavailable';Reason='Local app, capture or occurrence accounting incomplete'}
        }
    }
    if ($authored.Mode -cne 'authored' -or $passive.Mode -cne 'passive' -or
        $passive.Formations -ne 0 -or $passive.Occurrences -ne 0 -or $passive.NotAppended -ne 0 -or
        $passive.Rows.Count) { throw 'Selected client role or passive B evidence differs' }

    $finish = $Witness.HostFinish
    if ($finish.Run -ne $Identity.Run -or $finish.Session -ne $Identity.Session -or $finish.Process -ne $Identity.Host -or
        $finish.Leg -cne $Projection.Leg -or $finish.Tick -ne $final) { throw 'Selected Host finish identity or tick differs' }
    # Proposed linkage until the Host owner emits a distinct, typed terminal fact.
    if ($finish.Result -cne 'finished' -or !(Test-LiveTrialOccurrenceNumber $finish.SourceSequence)) {
        return @{Status='unavailable';Reason='Actual selected Host finish unavailable or incomplete'}
    }
    $actualFinish = @($AuthorityCapture | Where-Object { $_.sequence -eq $finish.SourceSequence })
    if ($actualFinish.Count -ne 1 -or $actualFinish[0].kind -cne 'gameplayTrialEnd' -or
        $actualFinish[0].leg -cne $finish.Leg -or $actualFinish[0].tick -ne $final -or
        $actualFinish[0].result -cne 'finished') {
        return @{Status='unavailable';Reason='No original selected Host finish row'}
    }

    $local = $authored
    if ($local.Formations -ne 5 -or !(Test-LiveTrialOccurrenceNumber $local.Occurrences) -or
        $local.Occurrences -ne $local.Rows.Count -or $local.Occurrences -gt 15 -or
        !(Test-LiveTrialOccurrenceNumber $local.NotAppended 0)) {
        return @{Status='unavailable';Reason='Local occurrence inventory incomplete'}
    }
    $offers = @($Projection.Readback.ClientA.Offers)
    $indexed = @{}
    $origins = @{}
    $completions = [Collections.Generic.HashSet[long]]::new()
    $notAppended = 0
    $previousLine = 0
    foreach ($row in $local.Rows) {
        foreach ($key in 'Epoch','Sequence','Target','FormationRef','OccurrenceRef','SourceLine') {
            if (!(Test-LiveTrialOccurrenceNumber $row[$key])) { throw "Invalid local occurrence $key" }
        }
        if (!(Test-LiveTrialOccurrenceNumber $row.Event 0) -or $row.Event -gt 4 -or
            $row.Epoch -ne $ClientA.Epoch -or $row.Kind -cnotin 'original','retry' -or
            $row.SourceLine -le $previousLine -or $row.SourceLine -ge $local.SourceLine -or
            $indexed.ContainsKey([long]$row.OccurrenceRef)) { throw 'Local occurrence identity or order differs' }
        $previousLine = $row.SourceLine
        $offer = @($offers | Where-Object { $_.Sequence -eq $row.Sequence -and $_.Target -eq $row.Target })
        if ($offer.Count -ne 1 -or $row.Target -ne $SegmentAnchorTick+12+$row.Event -or
            $offer[0].Epoch -ne $row.Epoch -or $offer[0].SourceSequence -ge $row.SourceLine -or
            $offer[0].ConfirmationRef -ge $offer[0].SourceSequence) { throw 'Local occurrence lacks its original offer and confirmation' }
        if ($row.Outcome -ceq 'unknown' -and $null -eq $row.CompletionOrdinal) {
            return @{Status='unavailable';Reason='Local append outcome unresolved'}
        }
        if ($row.Outcome -cnotin 'appended','not_appended' -or
            !(Test-LiveTrialOccurrenceNumber $row.CompletionOrdinal) -or $row.CompletionOrdinal -gt $local.Occurrences -or
            !$completions.Add($row.CompletionOrdinal)) { throw 'Local append completion differs' }
        if ($row.Outcome -ceq 'not_appended') { $notAppended++ }
        if ($row.Kind -ceq 'original') {
            if ($origins.ContainsKey([long]$row.Event) -or $row.FormationRef -in $origins.Values) {
                throw 'Local original formation reused'
            }
            $origins[[long]$row.Event]=$row.FormationRef
        }
        $indexed[[long]$row.OccurrenceRef]=$row
    }
    if ($origins.Count -ne 5 -or $notAppended -ne $local.NotAppended) {
        throw 'Local terminal occurrence totals differ'
    }
    foreach ($row in $local.Rows) {
        if ($origins[[long]$row.Event] -ne $row.FormationRef) { throw 'Local retry formation differs' }
    }
    $seen = [Collections.Generic.HashSet[long]]::new()
    foreach ($raw in @($AuthorityCapture | Where-Object { $_.kind -ceq 'gameplayTrial' -and $_.eventKind -ceq 'rawArrival' })) {
        if ($raw.provenance -cne 'observed') { return @{Status='unavailable';Reason='Actual raw provenance unavailable'} }
        if (!(Test-LiveTrialOccurrenceNumber $raw.occurrenceRef)) { throw 'Invalid raw occurrence reference' }
        $row = $indexed[[long]$raw.occurrenceRef]
        if (!$row -or !$seen.Add($raw.occurrenceRef) -or $row.Outcome -cne 'appended' -or
            $raw.leg -cne $Projection.Leg -or $raw.action -cne 'right' -or $raw.peer -ne $ClientA.Peer -or
            $raw.player -ne $ClientA.Player -or $raw.event -ne $row.Event -or $raw.arrivalKind -cne $row.Kind -or
            $raw.formationRef -ne $row.FormationRef -or $raw.epoch -ne $row.Epoch -or
            $raw.inputSequence -ne $row.Sequence -or $raw.targetTick -ne $row.Target) { throw 'Observed raw occurrence differs from local append' }
    }
    $unresolved = @($local.Rows | Where-Object { $_.Outcome -ceq 'appended' -and !$seen.Contains($_.OccurrenceRef) })
    if ($unresolved.Count) {
        return @{Status='unavailable';Reason='Local append lacks its independent raw observation';Unresolved=@($unresolved.OccurrenceRef)}
    }

    $copies = 0
    $released = [Collections.Generic.HashSet[long]]::new()
    foreach ($pair in $Projection.Collected) {
        $native = @($AuthorityCapture | Where-Object sequence -EQ $pair.SourceSequence)
        $origin = @($AuthorityCapture | Where-Object sequence -EQ $pair.RawRef)
        if ($native.Count -ne 1 -or $origin.Count -ne 1 -or
            $native[0].kind -cne 'gameplayTrial' -or $native[0].eventKind -cne 'collected' -or
            $origin[0].eventKind -cne 'rawArrival' -or $origin[0].arrivalKind -cne 'original' -or
            !(Test-LiveTrialOccurrenceNumber $pair.Ordinal 0) -or !$released.Add($pair.Ordinal) -or
            !(Test-LiveTrialOccurrenceNumber $pair.Copy 0) -or $pair.Copy -gt 1 -or
            $native[0].copy -ne $pair.Copy -or $native[0].occurrenceRef -ne $origin[0].occurrenceRef -or
            $native[0].formationRef -ne $origin[0].formationRef -or !$seen.Contains($origin[0].occurrenceRef)) {
            throw 'Collected release or copy lost its original observed occurrence'
        }
        if ($pair.Copy -eq 1) { $copies++ }
    }
    $required = if ($Projection.Leg -ceq 'zero') { 5 } else { 6 }
    $requiredCopies = if ($Projection.Leg -ceq 'zero') { 0 } else { 2 }
    if ($released.Count -ne $required -or $copies -ne $requiredCopies) {
        return @{Status='unavailable';Reason='Observed authored release or copy inventory incomplete'}
    }
    # RP38 already checks exact 58-tick Host/A/B field equality and pairs every release.
    foreach ($role in 'Host','A','B') {
        if ($Projection.Coverage[$role].Count -ne 58 -or $Projection.Coverage[$role][-1].Tick -ne $final) {
            return @{Status='unavailable';Reason="Missing final $role observation"}
        }
    }
    @{Status='proved';ObservedOccurrences=$seen.Count;KnownNotAppended=$notAppended;ObservedCopies=$copies;FinalTick=$final}
}
