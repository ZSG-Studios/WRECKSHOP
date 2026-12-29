function Select-LiveEarlyMovementPlan($Plan, $Scenario, [string] $Testing) {
    $steps = [Collections.Generic.List[object]]::new()
    $signals = [ordered]@{'host-ready'=$Plan.Signals['host-ready']}
    $expected = [ordered]@{}
    foreach ($step in $Plan.Steps) {
        if ($step.Role -cnotin @('Host','A','B') -or $step.Action -cnotin @('Start','Wait')) {
            throw 'Early movement plan is missing the A and B prefix'
        }
        $steps.Add($step.Clone())
        if ($step.Action -ceq 'Wait' -and $step.Signal -cne 'host-ready') { $signals[$step.Signal] = $Plan.Signals[$step.Signal] }
        if ($step.Action -ceq 'Wait' -and $step.Signal -ceq 'b-first-join') { break }
    }
    $waits = @($steps | Where-Object Action -CEQ 'Wait')
    if (($waits.Signal -join '|') -cne 'host-ready|a-baseline|a-entry|a-held-inside|a-exit|b-first-join' -or
        ((@($steps | Where-Object Action -CEQ 'Start')).Role -join '|') -cne 'Host|A|B') {
        throw 'Early movement plan has an unexpected prefix inventory'
    }
    foreach ($id in 'a-baseline','a-entry','a-held-inside','a-exit','b-first-join') {
        $sample = @($Scenario.Samples | Where-Object Id -CEQ $id)
        if ($sample.Count -ne 1) { throw 'Early movement plan lacks one expected checkpoint' }
        $expected[$id] = @{ Xmm=$sample[0].Xmm; Hits=$sample[0].Hits }
    }
    $a = @($steps | Where-Object { $_.Action -ceq 'Start' -and $_.Role -ceq 'A' })[0]
    $b = @($steps | Where-Object { $_.Action -ceq 'Start' -and $_.Role -ceq 'B' })[0]
    if (!$a.Script -or (Get-FileHash -LiteralPath $a.Script).Hash -cne $a.ScriptSha256) {
        throw 'Early movement source script differs from its materialized pin'
    }
    $prefix = @(foreach ($line in [IO.File]::ReadLines($a.Script)) {
        if ($line -cnotmatch '\A[0-9]+ ([0-9]+) (?:take|release|left|right)\z') { throw 'Early movement source script has an invalid row' }
        if ([long]$Matches[1] -le $signals['a-exit'].Tick) { $line }
    })
    if (!$prefix.Count) { throw 'Early movement source script has no A inputs' }
    $path = Join-Path $Testing 'early-movement-a.txt'
    $bytes = [Text.Encoding]::ASCII.GetBytes(($prefix -join [char]10) + "`n")
    $file = [IO.File]::Open($path,'CreateNew','Write')
    try { $file.Write($bytes,0,$bytes.Length) }
    finally { $file.Dispose() }
    $a.Script = $path
    $a.ScriptSha256 = (Get-FileHash -LiteralPath $path).Hash
    $b.Remove('Script')
    $b.Remove('ScriptSha256')

    foreach ($role in 'B','A','Host') {
        $steps.Add(@{Action='Stop'; Role=$role; Attempt=1; Mode='Clean'})
    }
    $diagnostic = $Plan.Clone()
    $diagnostic.Mode = 'EarlyMovement'
    $diagnostic.Steps = $steps.ToArray()
    $diagnostic.Signals = $signals
    $diagnostic.Scripts = @{'A:1'=@{Path=$a.Script; Sha256=$a.ScriptSha256}}
    $diagnostic.BlankSteps = @()
    $diagnostic.ProtectedControls = @()
    $diagnostic.Expected = $expected
    $diagnostic
}

function Read-LiveEarlyClientSample($Context, [string] $Signal, $Expected, [switch] $FirstBaseline) {
    $label = if ($Context.mode -eq 'OfflineLocal') { 'Offline local' } else { 'Early movement' }
    $phases = @($Context.phases | Where-Object signal -CEQ $Signal)
    if ($phases.Count -ne 1) { throw "$label lacks the observed $Signal phase" }
    $phase = $phases[0]
    $records = @($Context.children | ForEach-Object { $_.record } | Where-Object identity -EQ $phase.process)
    if ($records.Count -ne 1 -or $records[0].log -cne $phase.log -or $records[0].attempt -ne $phase.attempt -or
        $records[0].role -cne $phase.role -or $phase.line -le 0) { throw "$label process binding differs for $Signal" }
    $line = Get-Content -LiteralPath (Join-Path $Context.paths.logs $phase.log) |
        Select-Object -Skip ($phase.line - 1) -First 1
    $baseline = $FirstBaseline -or $Signal -cin @('a-baseline','b-first-join')
    if ($line -cnotmatch '\Aclient_observation local_us=[0-9]+ epoch=([0-9]+) tick=([0-9]+) body_id=([0-9]+) position_mm=\[(-?[0-9]+), (-?[0-9]+), (-?[0-9]+)\] owner=(?:None|Some\(([0-9]+)\)) revision=([0-9]+) contacts=([0-9]+) baseline=(true|false)\z' -or
        [long]$Matches[1] -ne $phase.epoch -or [long]$Matches[2] -ne $phase.tick -or
        [int]$Matches[4] -ne $Expected.Xmm -or [long]$Matches[9] -ne $Expected.Hits -or
        ($Matches[10] -ceq 'true') -ne $baseline) { throw "$label sample differs at $Signal" }
    @{
        tick=$phase.tick; bodyId=$Matches[3]; positionMm=@([int]$Matches[4],[int]$Matches[5],[int]$Matches[6])
        owner=$Matches[7]; revision=[long]$Matches[8]; contacts=[long]$Matches[9]
        process=$phase.process; log=$phase.log; line=$phase.line
    }
}

function Confirm-LiveEarlyMovement($Context, $Plan) {
    $before = Read-LiveEarlyClientSample $Context 'a-baseline' $Plan.Expected['a-baseline']
    $entry = Read-LiveEarlyClientSample $Context 'a-entry' $Plan.Expected['a-entry']
    $held = Read-LiveEarlyClientSample $Context 'a-held-inside' $Plan.Expected['a-held-inside']
    $moved = Read-LiveEarlyClientSample $Context 'a-exit' $Plan.Expected['a-exit']
    $joined = Read-LiveEarlyClientSample $Context 'b-first-join' $Plan.Expected['b-first-join']
    if ($before.tick -ge $entry.tick -or $entry.tick -ge $held.tick -or $held.tick -ge $moved.tick -or
        $entry.tick -ne $Plan.Signals['a-entry'].Tick -or $held.tick -ne $Plan.Signals['a-held-inside'].Tick -or
        $entry.process -ne $before.process -or $held.process -ne $before.process -or
        $entry.bodyId -cne $before.bodyId -or $held.bodyId -cne $before.bodyId -or
        $before.owner -or $moved.owner -cne [string]$Context.earlyAuthority.playerA -or
        $entry.owner -cne $moved.owner -or $held.owner -cne $moved.owner -or
        $joined.tick -lt $moved.tick -or
        $before.process -ne $moved.process -or $moved.process -eq $joined.process -or
        $before.bodyId -cne $moved.bodyId -or $moved.bodyId -cne $joined.bodyId -or
        $before.positionMm[0] -eq $moved.positionMm[0] -or $moved.revision -le $before.revision -or
        !$moved.owner -or $joined.owner -cne $moved.owner) { throw 'Early movement and baseline do not describe one controlled body' }

    foreach ($sample in $before,$entry,$held,$moved,$joined) {
        $commit = $Context.earlyAuthority.commits[[string]$sample.tick]
        $snapshot = $commit.snapshot
        if (!$snapshot -or [string]$snapshot.bodyId -cne $sample.bodyId -or
            ($snapshot.positionMm -join '|') -cne ($sample.positionMm -join '|') -or
            [string]$snapshot.owner -cne [string]$sample.owner -or
            $snapshot.revision -ne $sample.revision -or $snapshot.contacts -ne $sample.contacts) {
            throw "Early movement host and recipient disagree at tick $($sample.tick)"
        }
        $sample.hostSequence = $commit.sequence
    }
    if (!$Context.earlyAuthority.movementCount) { throw 'Early movement lacks an observed request-linked authoritative displacement' }
    @{
        before=$before; entry=$entry; held=$held; moved=$moved; firstBaseline=$joined
        authorityLog=$Context.earlyAuthority.log
        observedDisplacements=$Context.earlyAuthority.movementCount
    }
}
