#Requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $ValidationDirectory,
    [ValidateSet('Blank', 'A', 'B', 'BClean', 'BCrash', IgnoreCase = $false)] [string] $Role = 'Blank'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Read-Fields([string] $Line, [int] $Number) {
    $fields = @{ line = $Number }
    foreach ($field in [regex]::Matches($Line, ' (?<key>[a-z][a-z0-9_]*)=(?<value>.*?)(?= [a-z][a-z0-9_]*=|$)')) {
        $fields.Add($field.Groups['key'].Value, $field.Groups['value'].Value)
    }
    $fields
}

function Require-One($Rows, [string] $Description) {
    if ($null -eq $Rows -or $Rows.Count -ne 1) { throw "Expected one $Description" }
    $Rows[0]
}

function Read-Option([string] $Value, [string] $Name) {
    if ($Value -ceq 'None') { return $null }
    if ($Value -cmatch '^Some\(([0-9]+)\)$') { return [uint64]$Matches[1] }
    throw "Missing or malformed $Name"
}

function Read-Vector([string] $Value, [int] $Length) {
    $parts = @(ConvertFrom-Json -InputObject $Value)
    if ($parts.Count -ne $Length) { throw 'Unexpected vector length' }
    foreach ($part in $parts) {
        if ($part -isnot [long] -and $part -isnot [double]) { throw 'Invalid vector component' }
        if (![double]::IsFinite($part)) { throw 'Nonfinite vector component' }
    }
    $parts
}

function Read-OrdinaryFramePose($Rows, [string] $Kind, $Readback, $Extraction, $State, [uint64] $Epoch, [uint64] $Tick) {
    $frame = $Readback.bevy_frame
    $pose = Require-One $Rows.client_frame_pose[$frame] "$Kind frame pose for Bevy frame $frame"
    $request = Require-One @($Rows.client_frame_readback_request[$Kind] |
        Where-Object bevy_frame -CEQ $frame) "$Kind request for Bevy frame $frame"
    if ($pose.bevy_frame -cne $frame -or $pose.epoch -cne [string]$Epoch -or
        $pose.tick -cne [string]$Tick -or $pose.body_id -cne $State.body_id) {
        throw 'Client frame pose identity disagrees with the captured frame'
    }
    if ($request.screen -cne $Readback.screen -or $State.line -ge $pose.line -or
        $pose.line -ge $request.line -or $request.line -ge $Extraction.line) {
        throw 'Client frame pose and request must follow the observation and precede extraction'
    }

    $drawn = @(Read-Vector ($Extraction.visible_body_m -creplace '^Some\((.*)\)$', '$1') 3)
    $sampled = @(Read-Vector $pose.position_m 3)
    for ($axis = 0; $axis -lt 3; $axis++) {
        if ([Math]::Abs($drawn[$axis] - $sampled[$axis]) -gt 0.001) {
            throw 'Extracted pose differs from the client pose by more than 1 mm'
        }
    }
    @{ drawn = $drawn; poseLine = $pose.line; requestLine = $request.line }
}

function Measure-Pixels([string] $Path, [int] $Width, [int] $Height) {
    if ($Width -lt 320 -or $Height -lt 240 -or $Width -gt 7680 -or $Height -gt 4320) {
        throw 'Image dimensions are outside the witness sampling range'
    }
    Add-Type -AssemblyName PresentationCore
    $stream = [IO.File]::OpenRead($Path)
    try {
        $digest = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash
        $stream.Position = 0
        $decoder = [Windows.Media.Imaging.PngBitmapDecoder]::new(
            $stream, [Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat,
            [Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
        $frame = Require-One ($decoder.Frames) 'PNG frame'
        if ($frame.PixelWidth -ne $Width -or $frame.PixelHeight -ne $Height) {
            throw 'PNG dimensions disagree with the readback'
        }
        $bitmap = [Windows.Media.Imaging.FormatConvertedBitmap]::new(
            $frame, [Windows.Media.PixelFormats]::Bgra32, $null, 0)
        $stride = 4 * $Width
        $pixels = [byte[]]::new($stride * $Height)
        $bitmap.CopyPixels($pixels, $stride, 0)
    } finally {
        $stream.Dispose()
    }

    # Sample at pixel coordinates, keeping HUD and world measurements separate.
    # Color counts locate candidate marks. They do not read text or identify meshes.
    $counts = [ordered]@{ upperInk = 0; lowerInk = 0; clearBlue = 0; worldBlue = 0
        worldCyan = 0; worldAmber = 0; upperAmber = 0 }
    $upperRows = [Collections.Generic.List[int]]::new()
    $lowerRows = [Collections.Generic.List[int]]::new()
    $step = [Math]::Max(1, [int][Math]::Floor($Height / 480))
    for ($y = 0; $y -lt $Height; $y += $step) {
        $upper = $y -lt $Height * 0.40
        $lower = $y -ge $Height * 0.78
        $upperInk = $counts.upperInk
        $lowerInk = $counts.lowerInk
        for ($x = 0; $x -lt $Width; $x += $step) {
            $i = ($y * $Width + $x) * 4
            [int]$b = $pixels[$i]
            [int]$g = $pixels[$i + 1]
            [int]$r = $pixels[$i + 2]
            if ($pixels[$i + 3] -lt 240) { continue }
            $cyan = $b -ge 150 -and $g -ge 120 -and $g - $r -ge 32 -and $b -ge $g
            $amber = $r -ge 160 -and $g -ge 105 -and $g - $b -ge 34 -and $r -ge $g
            if (($upper -or $lower) -and $x -lt $Width * 0.60) {
                if (($b -ge 175 -and $g -ge 160 -and $r -ge 145) -or $cyan) {
                    if ($upper) { $counts.upperInk++ } else { $counts.lowerInk++ }
                }
                if ($upper -and $amber) { $counts.upperAmber++ }
            }
            if (!$lower -and (!$upper -or $x -ge $Width * 0.60)) {
                if ($b -gt $g -and $g -gt $r -and $b -le 38) { $counts.clearBlue++ }
                if ($b -gt $g -and $g -gt $r -and $b -ge 45 -and $b -le 150) { $counts.worldBlue++ }
                if ($cyan) { $counts.worldCyan++ }
                if ($amber) { $counts.worldAmber++ }
            }
        }
        if ($counts.upperInk -gt $upperInk) { $upperRows.Add($y) }
        if ($counts.lowerInk -gt $lowerInk) { $lowerRows.Add($y) }
    }
    @{ sha256 = $digest; width = $Width; height = $Height; step = $step; counts = $counts
       upperInkRows = $upperRows.ToArray(); lowerInkRows = $lowerRows.ToArray() }
}

function Read-ControlSample($Rows, $Pf1, [uint64] $BevyFrame) {
    $sample = Require-One $Rows.client_frame_control_sample["$BevyFrame"] "control sample at Bevy frame $BevyFrame"
    $extraction = Require-One $Rows.client_render_extraction["$BevyFrame"] "Movement extraction at Bevy frame $BevyFrame"
    foreach ($key in 'pf1_frame', 'extraction', 'fixed_visits', 'applied_samples', 'applied_cues') {
        if ($sample[$key] -cnotmatch '^[0-9]+$') { throw "Missing or malformed control sample $key" }
        $sample[$key] = [uint64]$sample[$key]
    }
    if ($sample.pf1_frame -eq 0 -or $sample.extraction -eq 0) { throw 'Invalid control sample identity' }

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
    . "$PSScriptRoot/../../live/performance.ps1"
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

function Read-LoggedFramePath([string] $Value) {
    $path = ConvertFrom-Json -InputObject $Value
    if ($path -isnot [string]) { throw 'Readback path is not a string' }
    if ($path.StartsWith('\\?\')) { return $path.Substring(4) }
    $path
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
    if ($numbered) { $Progress.hold = $hold }

    if (!$selected) {
        if ($Progress.attempts.Count -eq 4) { throw 'Frame control exhausted four candidates without a selected pair' }
        throw 'No frame control candidate selected within the extraction window'
    }
    $first = $selected.first
    $second = $selected.second
    if ($numbered -and ($first.outcome -cne 'readback' -or $second.outcome -cne 'readback')) {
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
            throw 'Adjacent rendered frames changed state/cue or applied a fixed step, confirmation, or cue'
        }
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
$report = [ordered]@{ schemaVersion = 1; scope = 'rendered-window-readback'; role = $Role
    status = 'unavailable'; runId = $null; sessionId = $null; process = $null; pid = $null; frames = @() }
$controlRequired = $false
$progress = $null
try {
    if (!$IsWindows) { throw 'The pixel witness requires PowerShell 7 on Windows with Windows imaging components' }
    $validation = Get-Item -LiteralPath $ValidationDirectory
    $subject = 'experiences/movement/multiplayer'
    if (!$validation.PSIsContainer -or $validation.FullName.Replace('\', '/') -notlike "*/.data/validation/$subject/*") {
        throw 'Use the launcher validation run directory'
    }
    $validationTree = $validation.Parent.Parent.Parent.Parent
    if ($validationTree.Name -ine 'validation' -or $validationTree.Parent.Name -ine '.data') {
        throw 'Use the exact launcher validation run directory'
    }
    $data = $validationTree.Parent.FullName
    $runName = $validation.Name
    $logs = Join-Path $data "logs/$subject/$runName"
    $testing = Join-Path $data "testing/$subject/$runName"
    if ($Role -ceq 'Blank') {
        $receipt = Get-Content -LiteralPath (Join-Path $validation.FullName 'blank-process.json') -Raw | ConvertFrom-Json -AsHashtable
        $record = @{ identity = $receipt.process; pid = $receipt.pid; log = 'blank-client.log'
            trace = 'blank-client.trace.jsonl'; frameDirectory = $receipt.frameDirectory }
        $kinds = @('blank')
    } else {
        $receipt = Get-Content -LiteralPath (Join-Path $validation.FullName 'launcher.json') -Raw | ConvertFrom-Json -AsHashtable
        $record = Require-One @($receipt.processes | Where-Object role -CEQ $Role) "$Role launcher process"
        $kinds = @('movement', 'contact')
        if ($record.Contains('frameControlRequested')) {
            if ($record.frameControlRequested -isnot [bool]) {
                $controlRequired = $true
                throw 'Invalid launcher frameControlRequested boolean'
            }
            $controlRequired = $record.frameControlRequested
        }
        if ($controlRequired) {
            if ($Role -cne 'A' -or $receipt.mode -cne 'EarlyMovement' -or $receipt.scope -cne 'windows-live-early-movement') {
                throw 'Frame control is scoped to role A in EarlyMovement'
            }
            $kinds += 'control-stall', 'control-first', 'control-second'
        }
        if ($record.identity -ne $receipt.roleIdentities[$Role]) { throw 'Launcher process identities disagree' }
    }
    if ($receipt.runId -cne $runName -or $receipt.sessionId -isnot [long] -or $receipt.sessionId -le 0 -or
        $record.identity -isnot [long] -or $record.identity -le 0 -or $record.pid -le 0) {
        throw 'Run or process receipt identity is invalid'
    }
    $report.runId = $receipt.runId
    $report.sessionId = $receipt.sessionId
    $report.process = $record.identity
    $report.pid = $record.pid

    $trace = Join-Path $logs $record.trace
    $header = Get-Content -LiteralPath $trace -TotalCount 1 | ConvertFrom-Json -AsHashtable
    if ($header.kind -cne 'capture' -or $header.schemaVersion -ne 1 -or $header.role -cne 'client' -or
        $header.runId -isnot [long] -or $header.runId -ne $receipt.sessionId -or
        $header.sessionId -isnot [long] -or $header.sessionId -ne $receipt.sessionId -or
        $header.process -isnot [long] -or $header.process -ne $record.identity) {
        throw 'Client capture header and process receipt disagree'
    }
    if ([string]::IsNullOrWhiteSpace($record.frameDirectory)) {
        throw 'No frame directory was recorded for the client process'
    }
    $directory = Join-Path $testing $record.frameDirectory
    $rows = @{ client_frame_readback = @{}; client_render_extraction = @{}
        client_observation = @{}; client_frame_pose = @{}; client_cue = @{}; client_frame_readback_request = @{} }
    $producers = 'client_frame_readback|client_render_extraction|client_observation|client_frame_pose|client_cue|client_frame_readback_request'
    if ($controlRequired) {
        $rows.client_frame_control_sample = @{}
        $rows.client_frame_control_hold = @{}
        $rows.client_frame_readback_error = @{}
        $rows.client_frame_control_candidate = @{}
        $rows.client_frame_control_search = @{}
        $producers += '|client_frame_control_sample|client_frame_control_hold|client_frame_readback_error|client_frame_control_candidate|client_frame_control_search'
    }
    $log = Join-Path $logs $record.log
    $number = 0
    # TI3 may still be appending Blank stdout while waiting for the reviewer.
    $stream = [IO.File]::Open($log, 'Open', 'Read', 'ReadWrite')
    $reader = [IO.StreamReader]::new($stream)
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            $number++
            if ($line -cnotmatch "^($producers) ") { continue }
            $name = $Matches[1]
            $fields = Read-Fields $line $number
            $key = switch ($name) {
                client_frame_readback { $fields.kind }
                client_frame_readback_request { $fields.kind }
                client_frame_readback_error { $fields.kind }
                client_frame_control_candidate { $fields.pair }
                client_frame_control_search { 'terminal' }

                client_render_extraction { $fields.bevy_frame }
                client_frame_pose { $fields.bevy_frame }
                client_frame_control_sample { $fields.bevy_frame }
                client_frame_control_hold { $fields.phase }
                client_cue { "$($fields.epoch)/$($fields.id)" }
                default { "$($fields.epoch)/$($fields.tick)" }
            }
            if (!$key) {
                if ($name -ceq 'client_frame_control_candidate') { throw 'Candidate transition lacks a pair ID' }
                continue
            }
            if (!$rows[$name].ContainsKey($key)) { $rows[$name][$key] = [Collections.Generic.List[object]]::new() }
            $rows[$name][$key].Add($fields)
        }
    } finally {
        $reader.Dispose()
    }

    if ($controlRequired) {
        # The renderer logs terminal writer failures through Bevy tracing on stderr.
        # Stderr line numbers do not share stdout's ordering.
        if ($record.stderr -and (Test-Path -LiteralPath (Join-Path $logs $record.stderr) -PathType Leaf)) {
            $stderrLine = 0
            foreach ($line in [IO.File]::ReadLines((Join-Path $logs $record.stderr))) {
                $stderrLine++
                $plain = $line -replace '\x1b\[[0-9;]*m', ''
                if ($plain -cnotmatch '(?:^|\s)(client_frame_readback_error kind=control-\S+ attempt=.*)$') { continue }
                $entry = Read-Fields $Matches[1] $stderrLine
                $entry.stderr = $true
                if (!$rows.client_frame_readback_error.ContainsKey($entry.kind)) {
                    $rows.client_frame_readback_error[$entry.kind] = [Collections.Generic.List[object]]::new()
                }
                $rows.client_frame_readback_error[$entry.kind].Add($entry)
            }
        }

        $numberedKinds = @(foreach ($producer in 'client_frame_readback_request', 'client_frame_readback', 'client_frame_readback_error') {
            $rows[$producer].Keys | Where-Object { $_ -cmatch '^control-0[1-4]-(first|second)$' }
        })
        $stallRows = $rows.client_frame_readback['control-stall']
        $nonLegacyKinds = @(@($rows.client_frame_readback_request.Keys) + @($rows.client_frame_readback.Keys) |
            Where-Object { $_ -ilike 'control-*' -and $_ -cnotin 'control-stall', 'control-first', 'control-second' })
        if ($rows.client_frame_control_candidate.Count -or $rows.client_frame_control_search.Count -or
            $numberedKinds.Count -or $nonLegacyKinds.Count -or
            ($stallRows -and $stallRows[0].ContainsKey('attempt'))) {
            $progress = @{ attempts = [Collections.Generic.List[object]]::new(); hold = $null; search = $null }
            $kinds = @($kinds | Where-Object { $_ -cnotin 'control-first', 'control-second' })
            $kinds += @($numberedKinds | Sort-Object -Unique)
        }
    }

    $report.frames = @(foreach ($kind in $kinds) {
        $entry = [ordered]@{ kind = $kind; status = 'unavailable' }
        try {
            $readback = Require-One $rows.client_frame_readback[$kind] "$kind readback"
            $extraction = Require-One $rows.client_render_extraction[$readback.bevy_frame] "$kind frame extraction"
            $screen = if ($kind -ceq 'blank') { 'Blank' } else { 'Movement' }
            if ($readback.bevy_frame -cnotmatch '^[0-9]+$' -or $readback.screen -cne $screen -or $extraction.screen -cne $screen -or
                $extraction.line -ge $readback.line -or $extraction.confirmed_tick -cne $readback.confirmed_tick -or
                $extraction.cue_id -cne $readback.cue_id -or $extraction.ui_mode -cne 'true' -or $extraction.ui_controls -cne 'true') {
                throw 'Readback and extraction disagree or the expected layout was absent'
            }
            $path = [IO.Path]::GetFullPath((Join-Path $directory "$kind.png"))
            $logged = Read-LoggedFramePath $readback.path
            if ($logged -ine $path) { throw 'Readback path does not match the expected process PNG' }
            $viewport = @(Read-Vector ($extraction.viewport -creplace '^Some\((.*)\)$', '$1') 2)
            if ($viewport[0] -ne [int]$readback.width -or $viewport[1] -ne [int]$readback.height) {
                throw 'Camera extent and readback dimensions disagree'
            }
            $entry.cameraMetres = @(Read-Vector ($extraction.camera_m -creplace '^Some\((.*)\)$', '$1') 3)
            $entry.cameraOrientation = @(Read-Vector ($extraction.camera_xyzw -creplace '^Some\((.*)\)$', '$1') 4)
            $epoch = Read-Option $extraction.epoch 'epoch'
            $tick = Read-Option $readback.confirmed_tick 'confirmed tick'
            $owner = Read-Option $extraction.owner 'owner'
            $cue = Read-Option $readback.cue_id 'cue ID'
            $entry.bevyFrame = [uint32]$readback.bevy_frame
            if ($kind -ceq 'contact') {
                $movement = Require-One $rows.client_frame_readback['movement'] 'preceding movement readback'
                if ($movement.bevy_frame -cnotmatch '^[0-9]+$' -or [uint32]$movement.bevy_frame -ge $entry.bevyFrame) {
                    throw 'Contact frame does not follow the movement frame'
                }
            }
            $entry.stdoutLines = @{ readback = $readback.line; extraction = $extraction.line }
            if ($kind -ceq 'blank') {
                if ($null -ne $epoch -or $null -ne $tick -or $null -ne $owner -or $null -ne $cue -or
                    $extraction.visible_body_m -cne 'None' -or $extraction.visible_sensor_cue -cne 'false') {
                    throw 'Blank extraction contains movement state'
                }
            } elseif (!$kind.StartsWith('control-')) {
                if ($null -eq $epoch -or $null -eq $tick -or $extraction.ui_tick -cne 'true' -or $extraction.ui_owner -cne 'true') {
                    throw 'Movement extraction lacks confirmed state or HUD'
                }
                $state = Require-One $rows.client_observation["$epoch/$tick"] 'confirmed observation'
                if ($state.body_id -cnotmatch '^[1-9][0-9]*$' -or $state.owner -cne $extraction.owner) {
                    throw 'Client state and extraction disagree'
                }
                $pose = Read-OrdinaryFramePose $rows $kind $readback $extraction $state $epoch $tick
                $entry.state = @{ epoch = $epoch; tick = $tick; bodyId = $state.body_id; owner = $owner
                    confirmedMillimetres = @(Read-Vector $state.position_mm 3); drawnMetres = $pose.drawn }
                $entry.stdoutLines.observation = $state.line
                $entry.stdoutLines.pose = $pose.poseLine
                $entry.stdoutLines.request = $pose.requestLine
                if ($kind -ceq 'contact' -or $null -ne $cue) {
                    if ($null -eq $cue) { throw 'Contact frame has no delivered cue ID' }
                    $delivered = Require-One $rows.client_cue["$epoch/$cue"] 'delivered cue'
                    if ($delivered.tick -cnotmatch '^[0-9]+$' -or [uint64]$delivered.tick -gt $tick -or
                        $delivered.line -ge $extraction.line) {
                        throw 'Delivered cue does not precede this extraction'
                    }
                    if ($kind -ceq 'contact' -and ($extraction.ui_cue -cne 'true' -or $extraction.visible_sensor_cue -cne 'true')) {
                        throw 'Contact extraction lacks the HUD cue or world cue'
                    }
                    $entry.cue = @{ id = $cue; tick = [uint64]$delivered.tick }
                    $entry.stdoutLines.cue = $delivered.line
                }
            }
            if ($kind.StartsWith('control-')) {
                $reused = @($rows.client_frame_readback.Keys | Where-Object { $_ -cne $kind } |
                    ForEach-Object { $rows.client_frame_readback[$_] } |
                    Where-Object bevy_frame -CEQ $readback.bevy_frame)
                if ($reused.Count) { throw 'Control frame ID is also assigned to a different readback' }
                if ($extraction.ui_tick -cne 'true' -or $extraction.ui_owner -cne 'true') {
                    throw 'Control frame lacks the confirmed state or owner HUD'
                }
                $entry.drawnMetres = @(Read-Vector ($extraction.visible_body_m -creplace '^Some\((.*)\)$', '$1') 3)
            }
            $entry.pixels = Measure-Pixels $path ([int]$readback.width) ([int]$readback.height)
            $entry.png = "$kind.png"
            if ($entry.pixels.counts.upperInk -eq 0 -or $entry.pixels.counts.lowerInk -eq 0 -or
                $entry.pixels.counts.worldBlue -eq 0 -or
                ($kind -ceq 'blank' -and $entry.pixels.counts.clearBlue -eq 0) -or
                ($kind -cne 'blank' -and ($entry.pixels.counts.worldCyan -eq 0 -or $entry.pixels.counts.worldAmber -eq 0)) -or
                ($kind -ceq 'contact' -and ($entry.pixels.counts.worldAmber -eq 0 -or $entry.pixels.counts.upperAmber -eq 0))) {
                throw 'Pixel samples are incomplete for this checkpoint'
            }
            $entry.status = 'needs-human-inspection'
        } catch {
            $entry.reason = $_.Exception.Message
        }
        $entry
    })
    if ($controlRequired) {
        $report.frameControl = Read-FrameControl $rows $report.frames $trace $header $directory $progress
    }
    if (@($report.frames | Where-Object status -CEQ 'needs-human-inspection').Count) {
        $report.status = 'needs-human-inspection'
    }
} catch {
    $report.reason = $_.Exception.Message
}
if ($controlRequired -and !$report.Contains('frameControl')) {
    $report.frameControl = @{ status = 'unavailable'; requested = $true; scope = 'client-render-control'; reason = $report.reason }
    if ($progress) {
        $report.frameControl.attempts = $progress.attempts.ToArray()
        $report.frameControl.hold = $progress.hold
        $report.frameControl.search = $progress.search
    }
}
$report | ConvertTo-Json -Depth 12
if ($controlRequired -and $report.frameControl.status -ceq 'unavailable') { exit 1 }
