#Requires -Version 7.2

function Test-LiveReplacementNumber($Value) {
    ($Value -is [int] -or $Value -is [long]) -and $Value -gt 0
}

function Read-LiveReplacementPrefix([string] $Directory, [string] $Basename) {
    if ($Basename -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9.-]{0,127}\z' -or $Basename.EndsWith('.')) {
        throw 'Expected a replacement log basename'
    }
    $path = Join-Path $Directory $Basename
    try { $item = Get-Item -LiteralPath $path -Force -ErrorAction Stop }
    catch [System.Management.Automation.ItemNotFoundException] { return }
    if ($item.PSIsContainer -or $item.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {
        throw 'Replacement log is not an ordinary file'
    }
    $stream = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    try {
        $length = $stream.Length
        if ($length -gt 8388608) { throw 'Replacement log exceeded the bounded polling size' }
        $bytes = [byte[]]::new([int]$length)
        $offset = 0
        while ($offset -lt $length) {
            $n = $stream.Read($bytes,$offset,[int]$length-$offset)
            if (!$n) { throw 'Replacement log changed while reading' }
            $offset += $n
        }
        $end = [array]::LastIndexOf($bytes,[byte]10)
        if ($end -lt 0) { return }
        $text = [Text.UTF8Encoding]::new($false,$true).GetString($bytes,0,$end).TrimStart([char]0xfeff)
        foreach ($line in $text.Split([char]10)) {
            if ($line.Length -gt 65536) { throw 'Oversized replacement log line' }
            $line.TrimEnd([char]13)
        }
    } finally { $stream.Dispose() }
}

function ConvertFrom-LiveReplacementJson([string] $Line) {
    try { $row = ConvertFrom-Json -InputObject $Line -AsHashtable -Depth 16 -ErrorAction Stop }
    catch { throw 'Invalid complete replacement JSON line' }
    if ($row -isnot [Collections.IDictionary]) { throw 'Expected a replacement JSON object' }
    $row
}

function Assert-LiveReplacementHeader($Header, [string] $Kind, $Session, $Process) {
    if ($Header.kind -cne $Kind -or $Header.schemaVersion -ne 1 -or
        !(Test-LiveReplacementNumber $Header.runId) -or $Header.runId -ne $Session -or
        !(Test-LiveReplacementNumber $Header.sessionId) -or $Header.sessionId -ne $Session -or
        !(Test-LiveReplacementNumber $Header.process) -or $Header.process -ne $Process) {
        throw 'Replacement capture producer identity mismatch'
    }
}

function Read-LiveReplacementFrame([string[]] $Lines, $Sources) {
    $baseline = $null
    $extractions = @{}
    $readback = $null
    for ($index = 0; $index -lt $Lines.Count; $index++) {
        $line = $Lines[$index]
        if ($line -cmatch '\Aclient_observation local_us=[0-9]+ epoch=([0-9]+) tick=([0-9]+) body_id=[0-9]+ .+ baseline=true\z') {
            if ($baseline) { throw 'Repeated replacement baseline' }
            $baseline = @{ epoch=[long]$Matches[1]; tick=[long]$Matches[2]; line=$index+1 }
        } elseif ($line -cmatch '\Aclient_render_extraction bevy_frame=([0-9]+) screen=Movement epoch=Some\(([0-9]+)\) confirmed_tick=Some\(([0-9]+)\) owner=\S+ cue_id=\S+ viewport=Some\(\[([1-9][0-9]*), ([1-9][0-9]*)\]\) camera_m=Some\(\[[^\]]+\]\) camera_xyzw=Some\(\[[^\]]+\]\) visible_body_m=Some\(\[[^\]]+\]\) ') {
            $frame = $Matches[1]
            if ($extractions.ContainsKey($frame)) { throw 'Repeated replacement extraction frame' }
            $extractions[$frame] = @{
                epoch=[long]$Matches[2]; tick=[long]$Matches[3]; width=[int]$Matches[4]; height=[int]$Matches[5]; line=$index+1
            }
        } elseif ($line.StartsWith('client_frame_readback kind=movement ',[StringComparison]::Ordinal)) {
            if ($line -cnotmatch '\Aclient_frame_readback kind=movement screen=Movement bevy_frame=([0-9]+) confirmed_tick=Some\(([0-9]+)\) cue_id=(?:None|Some\([0-9]+\)) width=([1-9][0-9]*) height=([1-9][0-9]*) path="[^\r\n]+[/\\]movement\.png"\z' -or $readback) {
                throw 'Malformed or repeated replacement movement readback'
            }
            $readback = @{frame=$Matches[1];tick=[long]$Matches[2];width=[int]$Matches[3];height=[int]$Matches[4];line=$index+1}
        }
    }
    if (!$readback) { return }
    $sample = $extractions[$readback.frame]
    if (!$baseline -or !$sample -or $baseline.epoch -le $Sources.OriginalEpoch -or
        $sample.epoch -ne $baseline.epoch -or $sample.tick -lt $baseline.tick -or
        $sample.tick -ne $readback.tick -or $sample.width -ne $readback.width -or $sample.height -ne $readback.height -or
        $sample.line -le $baseline.line -or $sample.line -ge $readback.line) {
        throw 'Replacement framebuffer readback does not match its extraction and baseline'
    }
    [ordered]@{
        EvidenceId="replacement-frame-$($readback.frame)-line-$($readback.line)"
        Process=$Sources.ReplacementProcess; Attempt=$Sources.ReplacementAttempt
        Epoch=$baseline.epoch; BaselineTick=$baseline.tick; Tick=$sample.tick
        Frame=[long]$readback.frame; BaselineLine=$baseline.line; ExtractionLine=$sample.line; ReadbackLine=$readback.line
    }
}

function Read-LiveReplacementAuthority([string[]] $Lines, $Sources, $Step, $Presentation) {
    if (!$Lines.Count) { return }
    Assert-LiveReplacementHeader (ConvertFrom-LiveReplacementJson $Lines[0]) 'authorityCapture' $Sources.SessionId $Sources.HostProcess
    $old = $null
    $retired = $null
    $activated = $null
    $closed = $false
    for ($i = 1; $i -lt $Lines.Count; $i++) {
        $row = ConvertFrom-LiveReplacementJson $Lines[$i]
        if ($closed) { throw 'Authority trace continued after footer' }
        if ($row.kind -ceq 'end') {
            $closed = $true
            if ($row.complete -isnot [bool] -or !$row.complete -or $row.droppedRecords -ne 0 -or
                $row.written -ne $i - 1 -or $row.attempted -ne $i - 1) {
                throw 'Incomplete replacement authority producer'
            }
            continue
        }
        if (!(Test-LiveReplacementNumber $row.sequence) -or $row.sequence -ne $i) {
            throw 'Authority replacement capture has a sequence gap'
        }
        if ($row.epoch -eq $Sources.OriginalEpoch -and $row.kind -ceq 'admittedPeer') {
            if ($old) { throw 'Ambiguous original authority admission' }
            $old = $row
        } elseif ($row.epoch -eq $Sources.OriginalEpoch -and $row.kind -ceq 'retiredPeer') {
            if ($retired) { throw 'Ambiguous original authority retirement' }
            $retired = $row
        } elseif ($row.epoch -eq $Presentation.Epoch -and $row.kind -ceq 'admittedPeer') {
            if ($activated) { throw 'Ambiguous replacement authority activation' }
            $activated = $row
        }
    }
    if (!$old -or !$retired -or !$activated) { return }
    if ($null -eq $retired.elapsedNs -or $null -eq $retired.oldExpiryNs -or
        $null -eq $activated.elapsedNs -or $null -eq $activated.tick) { return }
    foreach ($value in $old.peer,$old.player,$retired.peer,$retired.player,$activated.peer,$activated.player,
        $retired.elapsedNs,$retired.oldExpiryNs,$activated.elapsedNs,$retired.tick,$activated.tick) {
        if (!(Test-LiveReplacementNumber $value)) { throw 'Invalid observed replacement identity or host time' }
    }
    if ($retired.reason -cne 'replacement' -or $retired.peer -ne $old.peer -or $activated.peer -eq $old.peer -or
        $retired.player -ne $old.player -or $activated.player -ne $old.player -or
        $old.sequence -ge $retired.sequence -or $retired.sequence -ge $activated.sequence -or
        $retired.elapsedNs -gt $activated.elapsedNs -or $activated.elapsedNs -ge $retired.oldExpiryNs -or
        $retired.tick -gt $activated.tick -or $activated.tick -gt $Step.ByTick -or
        $activated.tick -gt $Presentation.BaselineTick) {
        throw 'Observed retirement and activation do not prove replacement before expiry'
    }
    [ordered]@{
        EvidenceId="replacement-authority-$($retired.sequence)-$($activated.sequence)"
        HostProcess=$Sources.HostProcess; OriginalProcess=$Sources.OriginalProcess; ReplacementProcess=$Sources.ReplacementProcess
        Player=$old.player; OriginalEpoch=$Sources.OriginalEpoch; ReplacementEpoch=$Presentation.Epoch
        RetirementSequence=$retired.sequence; ActivationSequence=$activated.sequence
        RetiredAtNs=$retired.elapsedNs; ActivatedAtNs=$activated.elapsedNs; OldExpiryNs=$retired.oldExpiryNs
        ActivationTick=$activated.tick; Reason=$retired.reason
    }
}

function Read-LiveReplacement {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][Collections.IDictionary] $Sources,
        [Parameter(Mandatory)][Collections.IDictionary] $Step
    )
    if ($Sources.RunId -isnot [string] -or !$Sources.RunId -or $Step.Role -cne 'Host' -or
        $Step.Kind -cnotin 'ReplacementInsideTimeout','ConcurrentReplacement' -or
        !(Test-LiveReplacementNumber $Step.ByTick) -or $Sources.ReplacementAttempt -ne 2) {
        throw 'Invalid replacement observation selector'
    }
    foreach ($field in 'SessionId','HostProcess','OriginalProcess','OriginalEpoch','ReplacementProcess','ReplacementAttempt') {
        if (!(Test-LiveReplacementNumber $Sources[$field])) { throw 'Missing replacement source identity' }
    }
    if (@($Sources.HostProcess,$Sources.OriginalProcess,$Sources.ReplacementProcess | Sort-Object -Unique).Count -ne 3 -or
        @($Sources.HostAuthority,$Sources.ReplacementTrace,$Sources.ReplacementLog | Sort-Object -Unique).Count -ne 3) {
        throw 'Replacement sources share a producer identity or log'
    }
    $trace = @(Read-LiveReplacementPrefix $Sources.LogDirectory $Sources.ReplacementTrace)
    if (!$trace.Count) { return }
    $header = ConvertFrom-LiveReplacementJson $trace[0]
    Assert-LiveReplacementHeader $header 'capture' $Sources.SessionId $Sources.ReplacementProcess
    if ($header.role -cne 'client') { throw 'Replacement presentation source is not a client trace' }
    $presentation = Read-LiveReplacementFrame @(Read-LiveReplacementPrefix $Sources.LogDirectory $Sources.ReplacementLog) $Sources
    if (!$presentation) { return }
    $authority = Read-LiveReplacementAuthority @(Read-LiveReplacementPrefix $Sources.LogDirectory $Sources.HostAuthority) $Sources $Step $presentation
    $observation = [ordered]@{ Presentation = $presentation }
    if ($authority) { $observation['Authority'] = $authority }
    $observation
}
