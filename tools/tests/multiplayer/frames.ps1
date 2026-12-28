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
    foreach ($field in [regex]::Matches($Line, ' (?<key>[a-z_]+)=(?<value>.*?)(?= [a-z_]+=|$)')) {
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

$report = [ordered]@{ schemaVersion = 1; scope = 'rendered-window-readback'; role = $Role
    status = 'unavailable'; runId = $null; sessionId = $null; process = $null; pid = $null; frames = @() }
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
        if ($record.identity -ne $receipt.roleIdentities[$Role]) { throw 'Launcher process identities disagree' }
        $kinds = @('movement', 'contact')
    }
    if ($receipt.runId -cne $runName -or $receipt.sessionId -isnot [long] -or $receipt.sessionId -le 0 -or
        $record.identity -isnot [long] -or $record.identity -le 0 -or $record.pid -le 0) {
        throw 'Run or process receipt identity is invalid'
    }
    $report.runId = $receipt.runId
    $report.sessionId = $receipt.sessionId
    $report.process = $record.identity
    $report.pid = $record.pid

    $header = Get-Content -LiteralPath (Join-Path $logs $record.trace) -TotalCount 1 | ConvertFrom-Json -AsHashtable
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
        client_observation = @{}; client_pose = @{}; client_cue = @{} }
    $log = Join-Path $logs $record.log
    $number = 0
    # TI3 may still be appending Blank stdout while waiting for the reviewer.
    $stream = [IO.File]::Open($log, 'Open', 'Read', 'ReadWrite')
    $reader = [IO.StreamReader]::new($stream)
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            $number++
            if ($line -cnotmatch '^(client_frame_readback|client_render_extraction|client_observation|client_pose|client_cue) ') { continue }
            $name = $Matches[1]
            $fields = Read-Fields $line $number
            $key = switch ($name) {
                client_frame_readback { $fields.kind }
                client_render_extraction { $fields.bevy_frame }
                client_cue { "$($fields.epoch)/$($fields.id)" }
                default { "$($fields.epoch)/$($fields.tick)" }
            }
            if (!$key) { continue }
            if (!$rows[$name].ContainsKey($key)) { $rows[$name][$key] = [Collections.Generic.List[object]]::new() }
            $rows[$name][$key].Add($fields)
        }
    } finally {
        $reader.Dispose()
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
            $logged = ConvertFrom-Json -InputObject $readback.path
            if ($logged.StartsWith('\\?\')) { $logged = $logged.Substring(4) }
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
            } else {
                if ($null -eq $epoch -or $null -eq $tick -or $extraction.ui_tick -cne 'true' -or $extraction.ui_owner -cne 'true') {
                    throw 'Movement extraction lacks confirmed state or HUD'
                }
                $state = Require-One $rows.client_observation["$epoch/$tick"] 'confirmed observation'
                $pose = Require-One $rows.client_pose["$epoch/$tick"] 'client pose'
                if ($state.body_id -cnotmatch '^[1-9][0-9]*$' -or $state.body_id -cne $pose.body_id -or
                    $state.owner -cne $extraction.owner -or $state.line -ge $extraction.line -or $pose.line -ge $extraction.line) {
                    throw 'Client state and extraction disagree'
                }
                $drawn = @(Read-Vector ($extraction.visible_body_m -creplace '^Some\((.*)\)$', '$1') 3)
                $sampled = @(Read-Vector $pose.position_m 3)
                for ($axis = 0; $axis -lt 3; $axis++) {
                    if ([Math]::Abs($drawn[$axis] - $sampled[$axis]) -gt 0.001) {
                        throw 'Extracted pose differs from the client pose by more than 1 mm'
                    }
                }
                $entry.state = @{ epoch = $epoch; tick = $tick; bodyId = $state.body_id; owner = $owner
                    confirmedMillimetres = @(Read-Vector $state.position_mm 3); drawnMetres = $drawn }
                $entry.stdoutLines.observation = $state.line
                $entry.stdoutLines.pose = $pose.line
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
    if (@($report.frames | Where-Object status -CEQ 'needs-human-inspection').Count) {
        $report.status = 'needs-human-inspection'
    }
} catch {
    $report.reason = $_.Exception.Message
}
$report | ConvertTo-Json -Depth 9
