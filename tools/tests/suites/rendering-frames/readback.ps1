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
    Assert-LiveFrameRequest $request $Extraction $Readback
    if ($State.line -ge $pose.line -or $pose.line -ge $request.line) {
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

# The cache exists for one invocation and one exact launcher process.
function Get-FrameReadback($Snapshot, [string] $Kind) {
    if ($Snapshot.Images.ContainsKey($Kind)) { return $Snapshot.Images[$Kind] }
    $rows = $Snapshot.Rows
    $directory = $Snapshot.Directory
    $entry = [ordered]@{ kind = $kind; status = 'unavailable' }
    try {
        $readback = Require-One $rows.client_frame_readback[$kind] "$kind readback"
        $extraction = Require-One $rows.client_render_extraction[$readback.bevy_frame] "$kind frame extraction"
        $path = [IO.Path]::GetFullPath((Join-Path $directory "$kind.png"))
        $camera = Read-LiveFrameScene $extraction $readback $kind $path
        $entry.cameraMetres = $camera.position
        $entry.cameraOrientation = $camera.orientation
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
            $request = Require-One @($rows.client_frame_readback_request[$kind] |
                Where-Object bevy_frame -CEQ $readback.bevy_frame) 'Blank request'
            Assert-LiveFrameRequest $request $extraction $readback
            $entry.stdoutLines.request = $request.line
        }
        if ($kind -cin 'movement','contact') {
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
                $entry.cue = @{ id = $cue; tick = [uint64]$delivered.tick }
                $entry.stdoutLines.cue = $delivered.line
            }
        }
        if ($kind.StartsWith('control-')) {
            $reused = @($rows.client_frame_readback.Keys | Where-Object { $_ -cne $kind } |
                ForEach-Object { $rows.client_frame_readback[$_] } |
                Where-Object bevy_frame -CEQ $readback.bevy_frame)
            if ($reused.Count) { throw 'Control frame ID is also assigned to a different readback' }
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
    $Snapshot.Images[$Kind] = $entry
    $entry
}
