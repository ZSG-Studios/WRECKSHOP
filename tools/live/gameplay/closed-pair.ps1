#Requires -Version 7.2
function Assert-ClosedTrialFile($File,$Label,$Leaf) {
    if ($File -isnot [Collections.IDictionary] -or $File.Path -isnot [string] -or
        ![IO.Path]::IsPathFullyQualified($File.Path) -or $File.Sha256 -isnot [string] -or
        $File.Sha256 -cnotmatch '\A[0-9A-F]{64}\z' -or !(Test-Path -LiteralPath $File.Path -PathType Leaf)) {
        throw "Missing independent $Label"
    }
    if ($Leaf -and [IO.Path]::GetFileName($File.Path) -cne $Leaf) { throw "Wrong original $Label name" }
    if ((Get-FileHash -LiteralPath $File.Path).Hash -cne $File.Sha256) { throw "Changed $Label" }
}

function Read-ClosedTrialProjection($Leg,$Source) {
    $review=$Source.Reviewed
    if ($Leg -cnotin 'zero','impaired' -or $review.Leg -isnot [string] -or $review.Leg -cne $Leg) { throw 'Wrong reviewed leg' }
    $names=@{Receipt='result.json';Launcher='launcher.json';Plan='materialized-plan.json';Authority='host.trace.jsonl.authority.jsonl';Worker='worker.log';A='client-a.log';B='client-b.log'}
    foreach ($name in 'Receipt','Launcher','Plan','Authority','Worker','A','B','Manifest','References','Metadata') {
        Assert-ClosedTrialFile $Source[$name] "$Leg $name" $names[$name]
    }
    foreach ($name in $names.Keys) {
        $parent=[IO.FileInfo]::new($Source[$name].Path).Directory
        $other=if ($name -cin 'Receipt','Launcher','Plan') {$Source.Launcher} else {$Source.Authority}
        if ($parent.Name -cne $review.RunId -or $parent.FullName -ine [IO.Path]::GetDirectoryName($other.Path)) {
            throw "Foreign $Leg $name run folder"
        }
    }
    if ($Source.Plan.Sha256 -cne $review.PlanSha256) { throw 'Materialized plan differs' }
    $schedule=Read-EV47PinnedDocument $Source.Plan.Path $Source.Plan.Sha256 'materialized trial plan'
    $mode=if ($Leg -ceq 'zero') {'GameplayZero'} else {'GameplayImpaired'}
    $a=$review.LauncherAnchor
    foreach ($field in 'AnchorTick','SegmentTick','FinalTick') {
        if (!(Test-LiveTrialFinishInteger $schedule[$field])) { throw "Invalid $Leg schedule $field" }
    }
    if ($schedule.Mode -isnot [string] -or $schedule.Mode -cne $mode -or $schedule.AnchorTick -ne $a -or
        $schedule.SegmentTick -ne ($a+812) -or $schedule.FinalTick -ne ($a+869)) { throw "Wrong $Leg schedule" }
    $proof=Read-LiveTrialLauncherDescriptor $Source.Receipt $Source.Launcher $Source.Authority $review
    $raw=Read-EV47PinnedDocument $Source.Launcher.Path $Source.Launcher.Sha256 'launcher'
    $meta=Read-EV47PinnedDocument $Source.Metadata.Path $Source.Metadata.Sha256 'independent launch metadata'
    $manifest=Read-EV47PinnedDocument $Source.Manifest.Path $Source.Manifest.Sha256 'manifest'
    $refs=Read-EV47PinnedDocument $Source.References.Path $Source.References.Sha256 'references'
    if ($meta.Contains('Launcher') -or $manifest.Run -ne $review.Run -or $manifest.Session -ne $review.Run -or
        $manifest.LauncherAnchor -ne $review.LauncherAnchor -or $manifest.Processes.Authority -ne $review.Host) {
        throw 'Foreign manifest or prefilled launcher'
    }
    foreach ($role in 'Authority','Worker','A','B') {
        $pin=$Source[$role].Sha256
        if ($pin -cne $manifest.Originals[$role] -or $pin -cne $refs.Originals[$role] -or
            $pin -cne $meta.Origins[$role].Sha256) { throw "Different original $role" }
        $record=switch ($role) {
            Authority {$raw.processes[0]}
            Worker {if ($raw.workers.Count -ne 1) {throw 'Missing unique worker'}; $raw.workers[0]}
            A {$raw.processes[1]}
            B {$raw.processes[2]}
        }
        if (!(Test-LiveTrialFinishInteger $record.identity) -or $record.identity -ne $manifest.Processes[$role] -or
            ($role -cne 'Authority' -and $record.log -cne $names[$role])) { throw "Original $role differs" }
        if ($role -ceq 'Worker' -and ($record.role -cne 'Worker' -or $record.pid -ne $meta.Worker.pid -or
            !(Test-LiveTrialFinishInteger $record.exit 0) -or $record.exit -ne 0 -or !$record.exitedAt)) { throw 'Worker closure differs' }
    }
    $null=Read-SH29WorkerCompletions (Read-SH29Lines $Source.Worker Worker) $meta.Worker
    Assert-ClosedTrialTiming $raw $manifest (Read-SH29Lines $Source.Authority Authority) $refs $a $Source.Authority
    $meta.Launcher=$proof
    $meta
}

function Get-ClosedTrialDrafts([Collections.IDictionary]$Sources) {
    if ($Sources.Count -ne 2 -or !$Sources.zero -or !$Sources.impaired) { throw 'Require both reviewed sources' }
    if ($Sources.zero.Reviewed.Run -eq $Sources.impaired.Reviewed.Run -or
        $Sources.zero.Reviewed.RunId -ceq $Sources.impaired.Reviewed.RunId) { throw 'Repeated trial run' }
    $drafts=@{}
    foreach ($leg in 'zero','impaired') {
        $drafts[$leg]=Read-ClosedTrialProjection $leg $Sources[$leg]
    }
    $drafts
}

function ConvertTo-ClosedTrialShape($Value) {
    if ($Value -is [Collections.IDictionary]) {
        $sorted=[ordered]@{}
        foreach ($name in ($Value.Keys | Sort-Object -CaseSensitive)) { $sorted[$name]=ConvertTo-ClosedTrialShape $Value[$name] }
        return $sorted
    }
    if ($Value -is [array]) {
        $items=[Collections.Generic.List[object]]::new()
        foreach ($item in $Value) { $items.Add((ConvertTo-ClosedTrialShape $item)) }
        return ,$items.ToArray()
    }
    $Value
}

function New-ClosedTrialExtraction([Collections.IDictionary]$Sources,[string]$OutputDirectory) {
    $ErrorActionPreference='Stop'
    $drafts=Get-ClosedTrialDrafts $Sources
    $pair=@{}
    foreach ($leg in 'zero','impaired') {
        $src=$Sources[$leg]
        Assert-ClosedTrialFile $src.Launch "$leg reviewed Launch" $null
        $bound=Read-EV47PinnedDocument $src.Launch.Path $src.Launch.Sha256 'reviewed Launch'
        if ((ConvertTo-Json -InputObject (ConvertTo-ClosedTrialShape $bound) -Depth 90 -Compress -WarningAction Stop) -cne
            (ConvertTo-Json -InputObject (ConvertTo-ClosedTrialShape $drafts[$leg]) -Depth 90 -Compress -WarningAction Stop)) {
            throw "Reviewed Launch differs from original $leg projection"
        }
        $pair[$leg]=@{}
        foreach ($key in 'Manifest','References','Launch','Authority','Worker','A','B') {
            $pair[$leg][$key]=$src[$key]
        }
    }
    $tuple=New-SH29GameplayTuple -Legs $pair -OutputDirectory $OutputDirectory
    [pscustomobject]@{Paths=$tuple.Paths;Status='PendingIndependentReview'}
}

function Compare-ClosedTrialExtraction($Extraction,[Collections.IDictionary]$ReviewedSha256) {
    if ($Extraction.Status -cne 'PendingIndependentReview' -or $ReviewedSha256.Count -ne 4) {
        throw 'Independent four-document review required'
    }
    foreach ($name in 'Manifest','References','zero','impaired') {
        if ($ReviewedSha256[$name] -isnot [string] -or $ReviewedSha256[$name] -cnotmatch '\A[0-9A-F]{64}\z') {
            throw "Missing independent review of $name"
        }
    }
    Invoke-EV47GameplayComparison -Paths $Extraction.Paths -ReviewedSha256 $ReviewedSha256
}

function Invoke-ClosedPairReview($Phase,$ReviewInput,$ReviewInputSha256) {
    $ErrorActionPreference='Stop'
    $request=Read-EV47PinnedDocument $ReviewInput $ReviewInputSha256 'pair review'
    if ($request.Phase -isnot [string] -or $Phase -cne $request.Phase -or $Phase -cnotin 'draft','extract','compare') {
        throw 'Closed review phase differs'
    }
    $root=[IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($ReviewInput))
    $output=Join-Path $root "paired-$Phase"
    if (Test-Path -LiteralPath $output) { throw 'Require fresh review output' }
    if ($Phase -ceq 'draft') {
        $values=Get-ClosedTrialDrafts $request.Sources
        $null=New-Item -ItemType Directory -Path $output
        foreach ($leg in 'zero','impaired') {
            $bytes=[Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $values[$leg] -Depth 90 -Compress -WarningAction Stop))
            $file=[IO.File]::Open((Join-Path $output "$leg.json"),[IO.FileMode]::CreateNew)
            try { $file.Write($bytes) } finally { $file.Dispose() }
        }
        return 'Drafts pending independent review'
    }
    if ($Phase -ceq 'extract') {
        $null=New-ClosedTrialExtraction $request.Sources $output
        return 'Extracted pair pending independent review'
    }
    $pins=@{};$paths=@{}
    foreach ($key in 'zero','impaired','Manifest','References') {
        $file=$request.Pair[$key]
        Assert-ClosedTrialFile $file "paired $key" "$key.json"
        $paths[$key]=$file.Path
        $pins[$key]=$file.Sha256
    }
    # Repeat the original-source joins against the reviewed set before EV47.
    $fresh=New-ClosedTrialExtraction $request.Sources $output
    foreach ($key in $paths.Keys) {
        $reviewed=Read-EV47PinnedDocument $paths[$key] $pins[$key] $key
        $replay=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($fresh.Paths[$key])) -AsHashtable -Depth 90
        $left=ConvertTo-Json -InputObject (ConvertTo-ClosedTrialShape $reviewed) -Depth 90 -Compress -WarningAction Stop
        $right=ConvertTo-Json -InputObject (ConvertTo-ClosedTrialShape (ConvertFrom-EV48JsonShape $replay)) -Depth 90 -Compress -WarningAction Stop
        if ($left -cne $right) {throw "Paired $key differs from closed originals"}
    }
    $result=Compare-ClosedTrialExtraction @{Paths=$paths;Status=$fresh.Status} $pins
    if ($result.Result -cne 'pass') { throw 'Incomplete reviewed comparison' }
    'Both closed gameplay legs compared'
}

function Assert-ClosedTrialTiming($Launcher,$Manifest,$Journal,$Refs,$Anchor,$File) {
    $fact=$Launcher.trialHandoff.retainedFact
    foreach ($field in 'anchorSourceTick','anchorLeadTicks','anchorTick') {
        if (!(Test-LiveTrialFinishInteger $Launcher[$field])) {throw "Missing launcher $field"}
    }
    if ($Launcher.anchorLeadTicks -ne 2700 -or $Launcher.anchorTick -ne $Anchor -or
        $Launcher.anchorSourceTick -ne ($Anchor-2700)) {throw 'Selected lead differs'}
    $expected=@{Run=$Manifest.Run;Session=$Manifest.Session;HostProcess=$Manifest.Processes.Authority
        WorkerProcess=$Manifest.Processes.Worker;Tick=$Launcher.anchorSourceTick}
    foreach ($key in $expected.Keys) {
        if (!(Test-LiveTrialFinishInteger $fact[$key]) -or $fact[$key] -ne $expected[$key]) {throw "Different retained $key"}
    }
    $lane=@($Journal | Where-Object { $_.kind -ceq 'laneCommit' -and $_.sequence -eq $fact.SourceSequence })
    if (!(Test-LiveTrialFinishInteger $fact.SourceSequence) -or $lane.Count -ne 1 -or
        !(Test-LiveTrialFinishInteger $lane[0].tick) -or $lane[0].tick -ne $fact.Tick -or
        $lane[0].snapshotStatus -cne 'observed') {throw 'Missing original anchor observation'}
    $bytes=[IO.File]::ReadAllBytes($File.Path)
    $off=$fact.SourceByteOffset
    $len=$fact.SourceByteLength
    if (!(Test-LiveTrialFinishInteger $off) -or !(Test-LiveTrialFinishInteger $len) -or
        $off -gt ($bytes.Length-$len) -or $bytes[$off-1] -ne 10 -or $bytes[$off+$len-1] -ne 10 -or
        [Array]::IndexOf($bytes,[byte]10,[int]$off) -ne ($off+$len-1)) {throw 'Wrong anchor row span'}
    $digest=[Security.Cryptography.SHA256]::Create()
    try {
        if ([Convert]::ToHexString($digest.ComputeHash($bytes)) -cne $File.Sha256 -or
            [Convert]::ToHexString($digest.ComputeHash($bytes,$off,$len)) -cne $Launcher.trialHandoff.retainedRowSha256) {throw 'Anchor row bytes differ'}
    } finally {$digest.Dispose()}
    $row=[Text.Encoding]::UTF8.GetString($bytes,$off,$len) | ConvertFrom-Json -AsHashtable
    if ($row.kind -cne 'laneCommit' -or $row.sequence -ne $fact.SourceSequence -or $row.tick -ne $fact.Tick) {throw 'Wrong anchor row'}
    $original=@{}
    $seen=@{}
    foreach ($row in $Journal) {
        if ($row.kind -cne 'gameplayTrial' -or $row.eventKind -cnotin 'rawArrival','sourceSlot') {continue}
        if ($row.eventKind -ceq 'rawArrival') {
            if ($row.arrivalKind -cne 'original') {continue}
            if ($Refs.RawArrivals.Sequences -notcontains $row.sequence -or
                !(Test-LiveTrialFinishInteger $row.arrivalOrdinal) -or
                !(Test-LiveTrialFinishInteger $row.arrivalTick) -or $original.ContainsKey([long]$row.arrivalOrdinal)) {throw 'Missing or duplicate original arrival'}
            $original[[long]$row.arrivalOrdinal]=$row
            continue
        }
        $id=[long]$row.originalArrivalOrdinal
        $raw=$original[$id]
        if (!$raw -or $seen.ContainsKey($id) -or $Refs.SourceSlots.Sequences -notcontains $row.sequence -or
            !(Test-LiveTrialFinishInteger $row.availableTick) -or $row.availableTick -ne $raw.arrivalTick -or
            $row.availableTick -gt $row.sourceTick -or $raw.sequence -ge $row.sequence -or
            $raw.event -ne $row.event -or $raw.occurrenceRef -ne $row.occurrenceRef) {throw 'Original arrival and source slot differ'}
        $seen[$id]=$true
    }
    if ($original.Count -ne 5 -or $seen.Count -ne 5) {throw 'Incomplete original arrival ledger'}
}

