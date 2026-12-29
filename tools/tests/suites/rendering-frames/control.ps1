function Read-ControlSample($Rows, $Pf1, [uint64] $BevyFrame) {
    $sample = Require-One $Rows.client_frame_control_sample["$BevyFrame"] "control sample at Bevy frame $BevyFrame"
    $extraction = Require-One $Rows.client_render_extraction["$BevyFrame"] "Movement extraction at Bevy frame $BevyFrame"
    foreach ($key in 'pf1_frame', 'extraction', 'fixed_visits', 'applied_samples', 'applied_cues') {
        if ($sample[$key] -cnotmatch '^[0-9]+$') { throw "Missing or malformed control sample $key" }
        $sample[$key] = [uint64]$sample[$key]
    }
    if ($sample.pf1_frame -eq 0 -or $sample.extraction -eq 0) { throw 'Invalid control sample identity' }
    if ($Pf1.requireFrameKey -or $extraction.ContainsKey('pf1_frame') -or $extraction.ContainsKey('pf1_status')) {
        Assert-LiveControlFrame $extraction $sample.pf1_frame
    }

    $statePattern = '^Some\(ConfirmedState \{ tick: ([0-9]+), body_id: ([1-9][0-9]*), position_mm: (\[-?[0-9]+, -?[0-9]+, -?[0-9]+\]), owner: (None|Some\([0-9]+\)), revision: ([0-9]+), contacts: ([0-9]+) \}\)$'
    if ($sample.confirmed -cnotmatch $statePattern) { throw 'Missing or malformed confirmed control state' }
    $state = @{ tick = [uint64]$Matches[1]; bodyId = $Matches[2]; position = $Matches[3]
        owner = $Matches[4]; revision = $Matches[5]; contacts = $Matches[6] }
    $epoch = Read-Option $sample.epoch 'control epoch'
    $cue = Read-Option $sample.cue_id 'control cue'
    $tick = Read-Option $extraction.confirmed_tick 'extracted tick'
    if ($null -eq $epoch -or $extraction.screen -cne 'Movement' -or $extraction.epoch -cne $sample.epoch -or
        $tick -ne $state.tick -or $extraction.owner -cne $state.owner -or $extraction.cue_id -cne $sample.cue_id -or
        $extraction.visible_floor -cne 'true' -or $extraction.visible_body_m -cnotmatch '^Some\(' -or
        $extraction.line -ge $sample.line) {
        throw "Control sample and Movement extraction disagree at Bevy frame $BevyFrame"
    }
    $observation = Require-One $Rows.client_observation["$epoch/$tick"] 'control confirmed observation'
    if ($observation.line -ge $extraction.line -or $observation.body_id -cne $state.bodyId -or
        $observation.position_mm -cne $state.position -or $observation.owner -cne $state.owner -or
        $observation.revision -cne $state.revision -or $observation.contacts -cne $state.contacts) {
        throw "Confirmed sample and client observation disagree at Bevy frame $BevyFrame"
    }
    $cueLine = $null
    if ($null -ne $cue) {
        $delivery = Require-One $Rows.client_cue["$epoch/$cue"] 'control cue delivery'
        if ($delivery.tick -cnotmatch '^[0-9]+$' -or [uint64]$delivery.tick -gt $tick -or
            $delivery.line -ge $extraction.line) {
            throw 'Control cue delivery does not precede its extraction'
        }
        $cueLine = $delivery.line
    }

    $frame = $Pf1.frames[$sample.pf1_frame]
    if ($null -eq $frame -or $frame.epoch -ne $epoch -or $frame.confirmedTick -ne $tick) {
        throw "Matching PF1 epoch/tick frame missing at Bevy frame $BevyFrame"
    }
    $links = @($Pf1.links[$sample.pf1_frame] | Where-Object { $null -ne $_ })
    if ($links.Count -ne $sample.applied_samples -or @($links | Where-Object {
        $_.epoch -ne $epoch -or $_.sequence -ge $frame.sequence -or $_.tick -gt $tick
    }).Count) { throw "PF1 confirmed links disagree at Bevy frame $BevyFrame" }
    $confirmed = Require-One $Pf1.confirmed["$epoch/$tick"] 'PF1 applied confirmation'
    if ($confirmed.frame -gt $sample.pf1_frame -or $confirmed.sequence -ge $frame.sequence) {
        throw 'PF1 applied confirmation does not precede its frame record'
    }

    @{
        bevyFrame = $BevyFrame; pf1Frame = $sample.pf1_frame; pf1Sequence = $frame.sequence
        extractionOrdinal = $sample.extraction; image = Read-OptionImage $sample.image
        fixedVisits = $sample.fixed_visits; appliedSamples = $sample.applied_samples
        appliedCues = $sample.applied_cues; epoch = $epoch; confirmed = $sample.confirmed; cue = $cue
        tick = $tick; extent = $frame.renderExtent.value; outputExtent = $frame.outputExtent.value
        stdoutLines = @{ sample = $sample.line; extraction = $extraction.line; observation = $observation.line; cue = $cueLine }
    }
}

function Read-OptionImage([string] $Value) {
    if ($Value -ceq 'None') { return $null }
    if ($Value -cmatch '^Some\("(control-stall|control-first|control-second|control-0[1-4]-(?:first|second))"\)$') { return $Matches[1] }
    throw 'Unrecognized frame control image marker'
}

function Read-ControlCapture([string] $Path, $Header) {
    . "$PSScriptRoot/../../../live/performance.ps1"
    $lines = [IO.File]::ReadAllLines($Path)
    $capture = Read-PerformanceCapture $lines $Header $Header 'client'
    if (!$capture.finished -or $capture.droppedRecords -ne 0 -or $capture.gaps.Count -ne 0) {
        throw 'Frame control requires a complete, lossless PF1 capture'
    }
    $frames = @{}
    foreach ($frame in $capture.samples) { $frames.Add([uint64]$frame.frame, $frame) }
    $links = @{}
    $confirmed = @{}
    foreach ($line in $lines) {
        if ($line -cnotmatch '"kind"\s*:\s*"link"') { continue }
        $link = ConvertFrom-Json -InputObject $line -AsHashtable
        if ($link.phase -cne 'clientConfirmed') { continue }
        $frameId = [uint64](Get-PerformanceInteger $link.frame 'clientConfirmed frame')
        $epoch = Get-PerformanceInteger $link.epoch 'clientConfirmed epoch'
        $tick = Get-PerformanceInteger $link.tick 'clientConfirmed tick'
        if (!$links.ContainsKey($frameId)) { $links[$frameId] = [Collections.Generic.List[object]]::new() }
        $links[$frameId].Add($link)
        if (!$confirmed.ContainsKey("$epoch/$tick")) {
            $confirmed["$epoch/$tick"] = [Collections.Generic.List[object]]::new()
        }
        $confirmed["$epoch/$tick"].Add($link)
    }
    @{ frames = $frames; links = $links; confirmed = $confirmed }
}

function Read-ControlImage($Rows, $Frames, $Pf1, [string] $Kind, [string] $Directory, [bool] $Numbered) {
    $request = Require-One $Rows.client_frame_readback_request[$Kind] "$Kind request"
    if ($request.kind -cne $Kind -or $request.attempt -cne '1' -or
        $request.screen -cne 'Movement' -or $request.bevy_frame -cnotmatch '^[1-9][0-9]*$') {
        throw "Invalid readback request for $Kind"
    }
    $sample = Read-ControlSample $Rows $Pf1 ([uint64]$request.bevy_frame)
    if ($sample.image -cne $Kind -or $request.line -ge $sample.stdoutLines.extraction) {
        throw "Readback request and extracted sample disagree for $Kind"
    }
    $sample.stdoutLines.request = $request.line
    $entry = Require-One @($Frames | Where-Object kind -CEQ $Kind) "$Kind report"
    if ($Numbered -and $Rows.client_frame_readback_error.ContainsKey($Kind)) {
        $errorRow = Require-One $Rows.client_frame_readback_error[$Kind] "$Kind terminal failure"
        $path = [IO.Path]::GetFullPath((Join-Path $Directory "$Kind.png"))
        if ($Rows.client_frame_readback.ContainsKey($Kind) -or $errorRow.bevy_frame -cne $request.bevy_frame -or
            $errorRow.kind -cne $Kind -or $errorRow.attempt -cne '1/1' -or
            (!$errorRow.ContainsKey('stderr') -and $errorRow.line -le $sample.stdoutLines.sample) -or
            [string]::IsNullOrWhiteSpace($errorRow.error) -or (Read-LoggedFramePath $errorRow.path) -ine $path) {
            throw "Missing or contradictory terminal failure for $Kind"
        }
        $entry.reason = $errorRow.error
        $sample.failure = @{ stream = $(if ($errorRow.ContainsKey('stderr')) { 'stderr' } else { 'stdout' }); line = $errorRow.line; reason = $errorRow.error }
        $sample.outcome = 'failed'
        $sample.unverifiedFilePresent = Test-Path -LiteralPath $path
        return $sample
    }

    if ($entry.status -cne 'needs-human-inspection') { throw "$Kind unavailable: $($entry.reason)" }
    if ($Numbered -and $Rows.client_frame_readback[$Kind][0].attempt -cne '1') {
        throw "Missing or invalid write attempt on $Kind readback"
    }
    if ($entry.bevyFrame -ne $sample.bevyFrame -or $sample.stdoutLines.sample -ge $entry.stdoutLines.readback -or
        (@($sample.extent) -join ',') -cne "$($entry.pixels.width),$($entry.pixels.height)" -or
        (@($sample.outputExtent) -join ',') -cne "$($entry.pixels.width),$($entry.pixels.height)") {
        throw "Image marker, order, or PF1 extent disagrees for $Kind"
    }
    $sample.stdoutLines.readback = $entry.stdoutLines.readback
    if ($Numbered) { $sample.outcome = 'readback' }
    $sample
}

function Read-ControlCandidates($Rows, $Frames, $Pf1, [string] $Directory, $Stall, $Progress) {
    $expected = @{ 'control-stall' = $true }
    $selected = $null
    $priorFrame = $Stall.bevyFrame
    $priorPf1 = $Stall.pf1Frame
    $priorOrdinal = $Stall.extractionOrdinal
    $priorLine = $Stall.stdoutLines.request
    $pairIds = @($Rows.client_frame_control_candidate.Keys | Sort-Object)
    for ($i = 0; $i -lt $pairIds.Count; $i++) {
        $id = ($i + 1).ToString('D2', [Globalization.CultureInfo]::InvariantCulture)
        if ($i -ge 4 -or $pairIds[$i] -cne $id -or $selected) {
            throw 'Frame control candidates exceed the cap, skip an ID, or continue after selection'
        }
        $transition = Require-One $Rows.client_frame_control_candidate[$id] "candidate $id transition"
        $firstKind = "control-$id-first"
        $expected.Add($firstKind, $true)
        $first = Read-ControlImage $Rows $Frames $Pf1 $firstKind $Directory $true
        if ($transition.first_frame -cne "$($first.bevyFrame)" -or $transition.next_frame -cnotmatch '^[1-9][0-9]*$' -or
            [uint64]$transition.next_frame -ne ($first.bevyFrame + 1) -or $first.bevyFrame -le $priorFrame -or
            $first.pf1Frame -le $priorPf1 -or $first.extractionOrdinal -le $priorOrdinal -or
            $first.stdoutLines.request -le $priorLine -or $transition.line -le $first.stdoutLines.request -or
            $first.extractionOrdinal -gt 360 -or $first.epoch -ne $Stall.epoch) {
            throw "Candidate $id frame identity or order disagrees"
        }
        $attempt = [ordered]@{ pair = $id; transition = $transition.status; reason = $transition.reason
            line = $transition.line; nextBevyFrame = [uint64]$transition.next_frame; first = $first }
        $Progress.attempts.Add($attempt)
        $priorFrame = $attempt.nextBevyFrame
        $priorPf1 = $first.pf1Frame
        $priorOrdinal = $first.extractionOrdinal
        # A new first request can follow the rejected update, never its unresolved first.
        $priorLine = $transition.line
        switch -CaseSensitive ($transition.status) {
            rejected {
                if ($transition.reason -cnotin @('next_frame_ineligible', 'extraction_cutoff') -or
                    ($transition.reason -ceq 'extraction_cutoff' -and $i -ne ($pairIds.Count - 1))) {
                    throw "Unexpected rejection reason or continuation after cutoff for candidate $id"
                }
            }
            selected {
                if ($transition.reason -cne 'unchanged') { throw "Unexpected selection reason for candidate $id" }
                $secondKind = "control-$id-second"
                $expected.Add($secondKind, $true)
                $second = Read-ControlImage $Rows $Frames $Pf1 $secondKind $Directory $true
                if ($second.bevyFrame -ne $attempt.nextBevyFrame -or $second.stdoutLines.request -le $transition.line) {
                    throw "Candidate $id second request does not match the selected update"
                }
                $attempt.second = $second
                $selected = @{ id = $id; first = $first; second = $second }
            }
            default { throw "Unknown terminal transition for candidate $id" }
        }
    }
    foreach ($producer in 'client_frame_readback_request', 'client_frame_readback', 'client_frame_readback_error') {
        foreach ($kind in $Rows[$producer].Keys) {
            if ($kind -ilike 'control-*' -and !$expected.ContainsKey($kind)) {
                throw "Unaccounted control image activity for $kind"
            }
        }
    }
    $search = Require-One $Rows.client_frame_control_search['terminal'] 'candidate search terminal'
    if ($search.pairs_started -cne "$($pairIds.Count)" -or $search.extraction -cnotmatch '^[0-9]+$' -or
        [uint64]$search.extraction -lt $Stall.extractionOrdinal -or $search.line -le $priorLine) {
        throw 'Candidate search terminal and its observed attempts disagree'
    }
    $ordinal = [uint64]$search.extraction
    if (($selected -and ($search.status -cne 'selected' -or $ordinal -ge $selected.second.extractionOrdinal)) -or
        (!$selected -and ($search.status -cne 'exhausted' -or ($pairIds.Count -lt 4 -and $ordinal -lt 360)))) {
        throw 'Candidate search terminal does not match selection or exhaustion'
    }
    $Progress.search = @{ status = $search.status; pairsStarted = $pairIds.Count; extractionOrdinal = $ordinal; stdoutLine = $search.line }
    $selected
}

function Assert-ConsecutiveControlFrames($Pairs) {
    foreach ($pair in $Pairs) {
        if ($pair.next.bevyFrame -ne ($pair.prior.bevyFrame + 1) -or $pair.next.pf1Frame -ne ($pair.prior.pf1Frame + 1) -or
            $pair.next.extractionOrdinal -ne ($pair.prior.extractionOrdinal + 1) -or $pair.next.epoch -ne $pair.prior.epoch -or
            $pair.next.stdoutLines.sample -le $pair.prior.stdoutLines.sample) {
            throw 'Control samples are not consecutive within their Movement epoch'
        }
    }
}

function Read-FrameControl($Rows, $Frames, [string] $Trace, $Header, [string] $Directory, $Progress) {
    $pf1 = Read-ControlCapture $Trace $Header
    $numbered = $null -ne $Progress
    $pf1.requireFrameKey = $numbered
    if (!$numbered) {
        # Historical single-attempt captures retain their original checks and output.
        foreach ($kind in 'control-stall', 'control-first', 'control-second') {
            $entry = Require-One @($Frames | Where-Object kind -CEQ $kind) "$kind report"
            if ($entry.status -cne 'needs-human-inspection') { throw "$kind unavailable: $($entry.reason)" }
        }
    }
    $stall = Read-ControlImage $Rows $Frames $pf1 'control-stall' $Directory $numbered
    if ($numbered) {
        $selected = Read-ControlCandidates $Rows $Frames $pf1 $Directory $stall $Progress
        if ($stall.outcome -cne 'readback') { throw 'Held frame has an explicit readback failure' }
    } else {
        $selected = @{
            first = Read-ControlImage $Rows $Frames $pf1 'control-first' $Directory $false
            second = Read-ControlImage $Rows $Frames $pf1 'control-second' $Directory $false
        }
    }
    $earlierMovement = 0
    foreach ($candidates in $Rows.client_render_extraction.Values) {
        if ($candidates.Count -ne 1) { continue }
        $row = $candidates[0]
        if ($row.screen -ceq 'Movement' -and $row.epoch -cmatch '^Some\([0-9]+\)$' -and
            $row.confirmed_tick -cmatch '^Some\([0-9]+\)$' -and $row.line -lt $stall.stdoutLines.extraction -and
            $row.bevy_frame -cmatch '^[0-9]+$' -and [uint64]$row.bevy_frame -lt $stall.bevyFrame) {
            $earlierMovement++
        }
    }
    if ($stall.extractionOrdinal -le 120 -or $earlierMovement -lt 120) {
        throw 'Hold did not follow the required Movement warmup'
    }

    $begin = Require-One $Rows.client_frame_control_hold['begin'] 'hold begin'
    $end = Require-One $Rows.client_frame_control_hold['end'] 'hold end'
    foreach ($mark in $begin, $end) {
        if ($mark.bevy_frame -cne "$($stall.bevyFrame)" -or $mark.pf1_frame -cne "$($stall.pf1Frame)" -or
            $mark.epoch -cne "Some($($stall.epoch))" -or $mark.tick -cne "Some($($stall.tick))" -or
            $mark.local_ns -cnotmatch '^[0-9]+$') { throw 'Hold marker identity disagrees with stall sample' }
    }
    $measured = $end.measured_ns
    if ($begin.requested_ms -cne '100' -or $measured -cnotmatch '^[0-9]+$' -or [uint64]$measured -lt 100000000 -or
        ([decimal]$end.local_ns - [decimal]$begin.local_ns) -lt [uint64]$measured -or
        $begin.line -le $stall.stdoutLines.sample -or $end.line -le $begin.line -or
        $end.line -ge ($Frames | Where-Object kind -CEQ 'control-stall').stdoutLines.readback) {
        throw 'Missing or insufficient measured 100 ms pre-render hold'
    }

    $before = Read-ControlSample $Rows $pf1 ($stall.bevyFrame - 1)
    $after = Read-ControlSample $Rows $pf1 ($stall.bevyFrame + 1)
    $holdNeighbors = @(@{ prior = $before; next = $stall }, @{ prior = $stall; next = $after })
    Assert-ConsecutiveControlFrames $holdNeighbors
    if ($after.stdoutLines.sample -le $end.line) { throw 'Next render sample did not follow the hold end' }
    $hold = @{ requestedMs = 100; measuredNs = [uint64]$measured; beginLine = $begin.line; endLine = $end.line
        beginLocalNs = [uint64]$begin.local_ns; endLocalNs = [uint64]$end.local_ns
        before = $before; stall = $stall; after = $after }
    if ($numbered) {
        $Progress.hold = $hold
        $hold.renderCompleteLine = Assert-LiveHoldRelease $stall $end $Rows.client_frame_control_stall_render_complete['terminal'] $Progress.attempts
    }

    if (!$selected) {
        if ($Progress.attempts.Count -eq 4) {
            $Progress.criteria = 'not-met'
            throw 'Frame control exhausted four candidates without a selected pair'
        }
        throw 'No frame control candidate selected within the extraction window'
    }
    $first = $selected.first
    $second = $selected.second
    if ($numbered -and ($first.outcome -cne 'readback' -or $second.outcome -cne 'readback')) {
        $Progress.criteria = 'not-met'
        throw 'Selected pair has an explicit readback failure'
    }
    if ($stall.bevyFrame -ge $first.bevyFrame -or $stall.pf1Frame -ge $first.pf1Frame -or
        $stall.epoch -ne $first.epoch -or $second.extractionOrdinal -gt 360) {
        throw 'Adjacent pair occurs outside the required Movement order or extraction window'
    }

    $baseline = Read-ControlSample $Rows $pf1 ($first.bevyFrame - 1)
    Assert-ConsecutiveControlFrames @(@{ prior = $baseline; next = $first }, @{ prior = $first; next = $second })
    foreach ($sample in $first, $second) {
        if ($sample.fixedVisits -ne 0 -or $sample.appliedSamples -ne 0 -or $sample.appliedCues -ne 0 -or
            $sample.confirmed -cne $baseline.confirmed -or $sample.cue -ne $baseline.cue) {
            if ($numbered) { $Progress.criteria = 'not-met' }
            throw 'Adjacent rendered frames changed state/cue or applied a fixed step, confirmation, or cue'
        }
    }
    if ($numbered) {
        $movement = Require-One @($Frames | Where-Object kind -CEQ 'movement') 'ordinary Movement report'
        if ($movement.status -cne 'needs-human-inspection') { throw 'Ordinary Movement readback unavailable for frame control' }
    }
    $result = @{
        status = 'needs-human-inspection'; requested = $true; scope = 'client-render-control'
        hold = $hold; pair = @{ baseline = $baseline; first = $first; second = $second }
    }
    if ($numbered) {
        $result.pair.id = $selected.id
        $result.attempts = $Progress.attempts.ToArray()
        $result.search = $Progress.search
    }
    $result
}
