#Requires -Version 7.2

function Test-LiveTrialAnchorInteger($Value, [long] $Minimum = 1) {
    ($Value -is [int] -or $Value -is [long]) -and $Value -ge $Minimum
}

function Read-LiveTrialHostAnchor {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string] $AuthorityPath,
        [Parameter(Mandatory)][long] $Run,
        [Parameter(Mandatory)][long] $Session,
        [Parameter(Mandatory)][long] $HostProcess,
        [Parameter(Mandatory)][long] $WorkerProcess,
        [Collections.IDictionary] $ExactRow
    )
    if ($Run -lt 1 -or $Session -lt 1 -or $HostProcess -lt 1 -or
        $WorkerProcess -lt 1 -or $HostProcess -eq $WorkerProcess) {
        throw 'Invalid reviewed Host or worker identity for trial anchor'
    }
    $window = 65536
    $headerLimit = 4096
    $utf8 = [Text.UTF8Encoding]::new($false, $true)
    try {
        $stream = [IO.File]::Open($AuthorityPath, 'Open', 'Read', 'ReadWrite')
    } catch [IO.FileNotFoundException] {
        if ($null -ne $ExactRow) { throw }
        return
    }
    $reader = [IO.BinaryReader]::new($stream, $utf8, $true)
    try {
        $length = $stream.Length
        $headSize = [int][Math]::Min($length, $headerLimit)
        $head = $reader.ReadBytes($headSize)
        if ($head.Length -ne $headSize) { throw 'Authority capture was truncated during anchor read' }
        $headerEnd = [Array]::IndexOf($head, [byte]10)
        if ($headerEnd -lt 0) {
            if ($null -ne $ExactRow -or $length -ge $headerLimit) {
                throw 'Trial authority capture header is missing or oversized'
            }
            return
        }
        $header = ConvertFrom-Json -AsHashtable -InputObject ($utf8.GetString($head, 0, $headerEnd).TrimEnd([char]13)) -ErrorAction Stop
        if ($header -isnot [Collections.IDictionary] -or $header.kind -cne 'authorityCapture' -or
            !(Test-LiveTrialAnchorInteger $header.schemaVersion) -or $header.schemaVersion -ne 1 -or
            !(Test-LiveTrialAnchorInteger $header.runId) -or $header.runId -ne $Run -or
            !(Test-LiveTrialAnchorInteger $header.sessionId) -or $header.sessionId -ne $Session -or
            !(Test-LiveTrialAnchorInteger $header.process) -or $header.process -ne $HostProcess) {
            throw 'Trial authority capture identity differs from reviewed Host'
        }

        if ($null -ne $ExactRow) {
            foreach ($name in 'Run','Session','HostProcess','WorkerProcess','Tick','SourceSequence','SourceByteOffset','SourceByteLength') {
                if (!(Test-LiveTrialAnchorInteger $ExactRow[$name])) {
                    throw "Missing or invalid exact trial anchor coordinate $name"
                }
            }
            if ($ExactRow.Run -ne $Run -or $ExactRow.Session -ne $Session -or
                $ExactRow.HostProcess -ne $HostProcess -or $ExactRow.WorkerProcess -ne $WorkerProcess) {
                throw 'Exact trial anchor identity differs from reviewed role identities'
            }
            $offset = [long]$ExactRow.SourceByteOffset
            $size = [long]$ExactRow.SourceByteLength
            if ($offset -le $headerEnd -or $size -gt $window -or $offset -gt $length - $size) {
                throw 'Exact trial anchor row is outside the retained capture'
            }
            $stream.Position = $offset - 1
            if ($stream.ReadByte() -ne 10) { throw 'Exact trial anchor is not on a row boundary' }
            $bytes = $reader.ReadBytes([int]$size)
            if ($bytes.Length -ne $size) { throw 'Authority capture was truncated during anchor read' }
            if ([Array]::IndexOf($bytes, [byte]10) -ne $bytes.Length - 1) {
                throw 'Exact trial anchor does not frame one complete row'
            }
            $start = 0
            $end = $bytes.Length - 1
        } else {
            $offset = [long][Math]::Max($headerEnd + 1, $length - $window)
            $start = 0
            $stream.Position = $offset - 1
            $aligned = $stream.ReadByte() -eq 10
            $size = [int]($length - $offset)
            $bytes = $reader.ReadBytes($size)
            if ($bytes.Length -ne $size) { throw 'Authority capture was truncated during anchor read' }
            if (!$aligned) {
                $boundary = [Array]::IndexOf($bytes, [byte]10)
                if ($boundary -lt 0) { return }
                $start = $boundary + 1
            }
            $end = [Array]::LastIndexOf($bytes, [byte]10)
        }

        # Inspect only complete records, newest first. Do not fall back from a
        # malformed canonical commit to an older seemingly valid anchor.
        while ($end -gt $start) {
            $previous = [Array]::LastIndexOf($bytes, [byte]10, $end - 1, $end - $start)
            $lineStart = if ($previous -lt $start) { $start } else { $previous + 1 }
            $text = $utf8.GetString($bytes, $lineStart, $end - $lineStart).TrimEnd([char]13)
            $row = ConvertFrom-Json -AsHashtable -InputObject $text -ErrorAction Stop
            if ($row -isnot [Collections.IDictionary] -or $row.kind -isnot [string]) {
                throw 'Malformed trial authority row'
            }
            if ($row.kind -ceq 'laneCommit') {
                $valid = $row.snapshotStatus -ceq 'observed' -and
                    $row.snapshot -is [Collections.IDictionary] -and
                    (Test-LiveTrialAnchorInteger $row.snapshot.bodyId) -and
                    (Test-LiveTrialAnchorInteger $row.tick) -and
                    (Test-LiveTrialAnchorInteger $row.sequence)
                if (!$valid) { throw 'Trial anchor lacks a committed tick or native source sequence' }
                if ($null -ne $ExactRow -and ($row.tick -ne $ExactRow.Tick -or $row.sequence -ne $ExactRow.SourceSequence)) {
                    throw 'Exact trial anchor tick or native source sequence differs'
                }
                return [ordered]@{
                    Run=$Run; Session=$Session; HostProcess=$HostProcess; WorkerProcess=$WorkerProcess
                    Tick=[long]$row.tick; SourceSequence=[long]$row.sequence
                    SourceByteOffset=[long]($offset + $lineStart)
                    SourceByteLength=[long]($end - $lineStart + 1)
                }
            }
            if ($null -ne $ExactRow) { throw 'Exact trial anchor is not a native lane commit' }
            if ($row.kind -ceq 'end') { throw 'Trial authority capture has already ended' }
            $end = $previous
        }
        if ($null -ne $ExactRow) { throw 'Exact trial anchor is unavailable' }
    } finally {
        $reader.Dispose()
        $stream.Dispose()
    }
}
