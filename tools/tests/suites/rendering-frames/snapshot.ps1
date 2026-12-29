# Read the process receipt and both original streams once for this review.
function Read-FrameSnapshot([string] $ValidationDirectory,
    [ValidateSet('Blank','A','B','BClean','BCrash', IgnoreCase=$false)] [string] $Role) {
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
            $receipt = Get-Content -LiteralPath (Join-Path $validation.FullName 'blank-process.json') -Raw | ConvertFrom-Json -AsHashtable -NoEnumerate
            if ($receipt -isnot [Collections.IDictionary]) { throw 'Expected a single Blank receipt' }
            $record = @{ identity = $receipt.process; pid = $receipt.pid; log = 'blank-client.log'
                trace = 'blank-client.trace.jsonl'; frameDirectory = $receipt.frameDirectory }
            $kinds = @('blank')
        } else {
            $receipt = Get-Content -LiteralPath (Join-Path $validation.FullName 'launcher.json') -Raw | ConvertFrom-Json -AsHashtable -NoEnumerate
            if ($receipt -isnot [Collections.IDictionary]) { throw 'Expected a single launcher receipt' }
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
        if ($receipt.runId -isnot [string] -or $receipt.runId -cne $runName -or $receipt.sessionId -isnot [long] -or $receipt.sessionId -le 0 -or
            $record.identity -isnot [long] -or $record.identity -le 0 -or $record.pid -isnot [long] -or $record.pid -le 0) {
            throw 'Run or process receipt identity is invalid'
        }
        $report.runId = $receipt.runId
        $report.sessionId = $receipt.sessionId
        $report.process = $record.identity
        $report.pid = $record.pid

        $trace = Join-Path $logs $record.trace
        $header = Get-Content -LiteralPath $trace -TotalCount 1 | ConvertFrom-Json -AsHashtable -NoEnumerate
        if ($header -isnot [Collections.IDictionary] -or $header.kind -isnot [string] -or $header.kind -cne 'capture' -or $header.schemaVersion -isnot [long] -or $header.schemaVersion -ne 1 -or
            $header.role -isnot [string] -or $header.role -cne 'client' -or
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
            $rows.client_frame_control_stall_render_complete = @{}
            $producers += '|client_frame_control_stall_render_complete'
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
                $fields = ConvertFrom-LiveFrameLine $line $number
                $key = switch ($name) {
                    client_frame_readback { $fields.kind }
                    client_frame_readback_request { $fields.kind }
                    client_frame_readback_error { $fields.kind }
                    client_frame_control_candidate { $fields.pair }
                    client_frame_control_search { 'terminal' }
                    client_frame_control_stall_render_complete { 'terminal' }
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
                    $entry = ConvertFrom-LiveFrameLine $Matches[1] $stderrLine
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
                $progress = @{ criteria = 'inconclusive'; attempts = [Collections.Generic.List[object]]::new(); hold = $null; search = $null }
                $kinds = @($kinds | Where-Object { $_ -cnotin 'control-first', 'control-second' })
                $kinds += @($numberedKinds | Sort-Object -Unique)
            }
        }
        return @{
            Report=$report; ControlRequired=$controlRequired; Kinds=$kinds; Rows=$rows
            Directory=$directory; Trace=$trace; Header=$header; Progress=$progress; Images=@{}
        }
    } catch {
        $report.reason = $_.Exception.Message
        if ($controlRequired) {
            $report.frameControl = @{ status='unavailable'; requested=$true; scope='client-render-control'; reason=$report.reason }
        }
        return @{ Report=$report; ControlRequired=$controlRequired }
    }
}
