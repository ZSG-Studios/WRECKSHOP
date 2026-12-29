#Requires -Version 7.2

function Select-LiveLaneLimitPlan([hashtable] $Plan) {
    $source = $Plan.Scripts['A:1']
    if ($Plan.Experience -cne 'movement' -or $Plan.Subject -cne 'experiences/movement/multiplayer' -or
        $Plan.BeforeB -cne 'a-exit' -or $Plan.Signals['host-ready'].Kind -cne 'HostReady' -or
        $Plan.Signals['host-ready'].SourceRole -cne 'Host' -or !$source.Path) {
        throw 'Lane limit needs the pinned, materialized first-playable plan'
    }
    $anchor = [long]$Plan.AnchorTick
    $lane = Get-LiveLaneLimitPlan -AnchorTick $anchor

    # Reuse the run-local input directory already created by the common planner.
    $path = Join-Path (Split-Path -Parent $source.Path) 'lane-limit-A.txt'
    $bytes = [Text.Encoding]::ASCII.GetBytes(($lane.Rows -join [char]10) + [char]10)
    $file = [IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
    try { $file.Write($bytes,0,$bytes.Length) } finally { $file.Dispose() }
    $script = @{Path=$path; Sha256=(Get-FileHash -LiteralPath $path).Hash}

    $progress = @{ Id='lane-crossing-progress'; Tick=(Get-LiveScenarioTick $anchor 2638) }
    $hostSamples = @($lane.Checkpoints + $progress | Sort-Object Tick)
    $signals = [ordered]@{
        'host-ready' = $Plan.Signals['host-ready'].Clone()
        'lane-a-baseline' = @{ Kind='FirstBaseline'; SourceRole='A'; Stream='stdout'; Attempt=1; ByTick=$lane.FirstABaselineByTick }
        'lane-a-owned' = @{ Kind='ConfirmedTick'; SourceRole='A'; Stream='stdout'; Tick=$lane.AOwnedTick }
        'lane-b-baseline' = @{ Kind='FirstBaseline'; SourceRole='B'; Stream='stdout'; Attempt=1; ByTick=$lane.PassiveBBaselineByTick }
    }
    $hostWaits = foreach ($sample in $hostSamples) {
        $signals[$sample.Id] = @{ Kind='ConfirmedTick'; SourceRole='Host'; Stream='trace'; Tick=$sample.Tick }
        @{ Action='Wait'; Role='Host'; Signal=$sample.Id }
    }
    $result = $Plan.Clone()
    $result.Mode = 'LaneLimit'
    $result.BeforeB = 'lane-a-owned'
    $result.Signals = $signals
    $result.BlankSteps = @()
    $result.ProtectedControls = @()
    $result.Scripts = @{'A:1' = $script}
    $result.LaneLimit = @{ Checkpoints=$lane.Checkpoints; Progress=$progress }
    $result.Steps = @(
        @{ Action='Start'; Role='Host' }
        @{ Action='Wait'; Role='Host'; Signal='host-ready' }
        @{ Action='Start'; Role='A'; Player='A'; Attempt=1; Participant='A:1'; Script=$script.Path; ScriptSha256=$script.Sha256 }
        @{ Action='Wait'; Role='A'; Signal='lane-a-baseline' }
        @{ Action='Wait'; Role='A'; Signal='lane-a-owned' }
        @{ Action='Start'; Role='B'; Player='B'; Attempt=1; Participant='B:1' }
        @{ Action='Wait'; Role='B'; Signal='lane-b-baseline' }
        $hostWaits
        @{ Action='Stop'; Role='B'; Attempt=1; Mode='Clean' }
        @{ Action='Stop'; Role='A'; Attempt=1; Mode='Clean' }
        @{ Action='Stop'; Role='Host'; Mode='Clean' }
    )
    $result
}

function Confirm-LiveLaneLimitClientPhase($Context, [string] $Signal) {
    $sample = Read-LiveEarlyClientSample $Context $Signal @{Xmm=-100; Hits=0} -FirstBaseline:($Signal -cne 'lane-a-owned')
    switch -CaseSensitive ($Signal) {
        'lane-a-baseline' {
            if ($sample.owner) { throw 'Lane limit A baseline already has an owner' }
            $Context.laneLimitClients.initial = $sample
        }
        'lane-a-owned' {
            $initial = $Context.laneLimitClients.initial
            if (!$initial -or $sample.process -ne $initial.process -or $sample.bodyId -cne $initial.bodyId -or
                $sample.tick -le $initial.tick -or !$sample.owner) { throw 'Lane limit A did not acquire the observed body' }
            $Context.laneLimitClients.holding = $sample
        }
        'lane-b-baseline' {
            $holding = $Context.laneLimitClients.holding
            if (!$holding -or $sample.process -eq $holding.process -or $sample.bodyId -cne $holding.bodyId -or
                $sample.tick -lt $holding.tick -or $sample.owner -cne $holding.owner -or $sample.revision -ne $holding.revision) {
                throw 'Lane limit passive B baseline differs from the observed holding state'
            }
            $Context.laneLimitClients.passive = $sample
        }
    }
}

function Assert-LiveLaneLimitStopWindow($Context, $Plan) {
    $hostRecord = $Context.active.Host.record
    if (!$hostRecord -or !$Context.laneLimitClients.passive) { throw 'Lane limit clean stop needs Host and the passive B baseline' }
    foreach ($sample in ($Plan.LaneLimit.Checkpoints + $Plan.LaneLimit.Progress)) {
        $phases = @($Context.phases | Where-Object signal -CEQ $sample.Id)
        if ($phases.Count -ne 1 -or $phases[0].role -cne 'Host' -or $phases[0].process -ne $hostRecord.identity -or
            $phases[0].log -cne $hostRecord.authority -or $phases[0].tick -ne $sample.Tick -or $phases[0].line -lt 1) {
            throw "Lane limit clean stop lacks the bound $($sample.Id) observation"
        }
    }
}

function Assert-LiveLaneLimitCommit($Row, $Expected) {
    $direction = switch -CaseSensitive ($Expected.Action) {
        'left'  { -1 }
        'right' { 1 }
        default { throw 'Lane limit checkpoint lacks a movement direction' }
    }
    if (($Row.committedDirection -isnot [long] -and $Row.committedDirection -isnot [int]) -or
        $Row.committedDirection -ne $direction -or
        ($Row.requestId -isnot [long] -and $Row.requestId -isnot [int]) -or $Row.requestId -le 0 -or $Row.snapshotStatus -cne 'observed' -or
        !$Row.snapshot -or $Row.snapshot.positionMm -isnot [array] -or $Row.snapshot.positionMm.Count -ne 3 -or
        ($Row.snapshot.positionMm[0] -isnot [long] -and $Row.snapshot.positionMm[0] -isnot [int]) -or
        $Row.snapshot.positionMm[0] -ne $Expected.After -or
        ($Row.beforeXMm -isnot [long] -and $Row.beforeXMm -isnot [int]) -or
        ($Row.afterXMm -isnot [long] -and $Row.afterXMm -isnot [int]) -or
        $Row.beforeXMm -ne $Expected.Before -or $Row.afterXMm -ne $Expected.After -or
        ($Expected.Before -eq $Expected.After -and ($Row.began -isnot [bool] -or $Row.began))) {
        throw "Lane limit authority commit differs at $($Expected.Id)"
    }
}