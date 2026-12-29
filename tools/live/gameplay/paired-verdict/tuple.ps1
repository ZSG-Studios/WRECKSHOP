#Requires -Version 7.2
# Dot-source beside the pinned public evidence readers. Never launches a role.
$sh29Reader = Join-Path $PSScriptRoot '../paired-comparison/compare.ps1'
if ((Get-FileHash -LiteralPath $sh29Reader).Hash -cne '83B1D8D6D062A3DE8C3A5E15D6FECD3D2A6977CF51871794F67F4A5B9DE008F2') { throw 'EV50 reader drift' }
. $sh29Reader
$sh29Projection = Join-Path $PSScriptRoot '../trace-readback/reader.ps1'
Assert-EV47CodePin $sh29Projection '0AC74BA207EE7954D013F7A11D62A6A552959847D5A916912C0F55301FB3CC9C'
. $sh29Projection
$sh29Comparison=Join-Path $PSScriptRoot '../checkpoints/compare.ps1'
Assert-EV47CodePin $sh29Comparison 'DBD1A8D529B7B51982DA4D8AD00AA20536DFBD4A7FE7EE77AA9D17C6F46D3979'
Assert-EV47CodePin (Join-Path $PSScriptRoot '../checkpoints/expected.psd1') '9364788B80C15584C87D407D672F2D921604BB83F79DEEA120CC1BAE805BCA8A'
. $sh29Comparison

$sh29Closure=Join-Path $PSScriptRoot '../occurrence-closure/occurrence-closure.ps1'
Assert-EV47CodePin $sh29Closure 'B699418FE48F442C24EABDCBBC065525810FC5519B06E089AD2A0A1F1F572918'
. $sh29Closure

function Read-SH29Witness($Bundle) {
    $ends=@($Bundle.AuthorityCapture | Where-Object kind -CEQ 'gameplayTrialEnd')
    if (!$ends.Count) { return $null }
    if ($ends.Count -ne 1) { throw 'Repeated selected Host finish' }
    $end=$ends[0]
    $final=$Bundle.SegmentAnchorTick+57
    if ($end.leg -isnot [string] -or $end.result -isnot [string] -or !(Test-LiveTrialOccurrenceNumber $end.sequence) -or
        !(Test-LiveTrialOccurrenceNumber $end.tick 0) -or
        !(Test-LiveTrialOccurrenceNumber $end.finalTick) -or
        $end.finalTick -ne $final -or $end.leg -cne $Bundle.Leg -or
        $end.result -cnotin 'finished','unfinished','refused','lost') {
        throw 'Malformed or mismatched selected Host finish'
    }
    if ($end.result -cne 'finished') { return @{Unavailable="Selected Host finish result $($end.result)"} }
    if ($end.tick -ne $final) { throw 'Selected Host finish tick differs' }
    $journal=$Bundle.AuthorityCapture
    $commits=@($journal | Where-Object { $_.kind -ceq 'laneCommit' -and $_.tick -eq $final })
    if (!$commits.Count) { return @{Unavailable='Missing selected final lane commit'} }
    $commit=$commits[0]
    if ($commits.Count -ne 1 -or $commit.snapshotStatus -isnot [string] -or $commit.snapshotStatus -cne 'observed' -or
        $commit.snapshot -isnot [Collections.IDictionary] -or !$commit.snapshot.Count -or
        !(Test-LiveTrialOccurrenceNumber $commit.tick) -or
        !(Test-LiveTrialOccurrenceNumber $commit.sequence) -or
        $commit.sequence -ne [array]::IndexOf($journal,$commit) -or
        $end.sequence -ne [array]::IndexOf($journal,$end) -or
        $commit.sequence -ge $end.sequence) {
        throw 'Selected final lane commit shape or order differs'
    }
    $header=$journal[0]
    $mode=switch -CaseSensitive ($Bundle.Leg) {
        zero {'GameplayZero'}
        impaired {'GameplayImpaired'}
        default {throw 'Unknown selected leg'}
    }
    @{HostFinish=@{Kind=$end.kind;Run=$header.runId;Session=$header.sessionId
          Process=$header.process;HostProcess=$header.process;Mode=$mode;Leg=$end.leg
          Tick=$end.tick;FinalTick=$end.finalTick;Result=$end.result
          SourceSequence=$end.sequence;LaneCommitSequence=$commit.sequence}}
}

function Read-SH29Lines($File,[string]$Role) {
    $bytes = [IO.File]::ReadAllBytes($File.Path)
    $digest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
    if ($digest -cne $File.Sha256) { throw "$Role original bytes differ" }
    if ($Role -ceq 'Worker' -and (!$bytes.Length -or $bytes[-1] -ne 10)) {
        throw 'Incomplete observation log line'
    }
    $text = [Text.UTF8Encoding]::new($false,$true).GetString($bytes).TrimStart([char]0xfeff)
    $reader = [IO.StringReader]::new($text)
    $lines = [Collections.Generic.List[object]]::new()
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            if ($Role -cin 'A','B') { $lines.Add($line); continue }
            $row = ConvertFrom-Json -InputObject $line -AsHashtable -Depth 64 -ErrorAction Stop
            if ($row -isnot [Collections.IDictionary]) { throw "$Role requires original JSONL objects" }
            $lines.Add((ConvertFrom-EV48JsonShape $row))
        }
    } finally { $reader.Dispose() }
    if (!$lines.Count) { throw "Empty $Role source" }
    return ,$lines.ToArray()
}

function Read-SH29WorkerCompletions([object[]]$Rows,$Worker) {
    $end=$Rows[-1]
    if ($end.kind -cne 'worker_footer' -or $end.complete -isnot [bool] -or !$end.complete -or
        $end.Contains('sequence')) { throw 'Missing complete final worker footer' }
    Assert-ObservationNumber $end.schemaVersion 'worker footer schema' 1
    if ($end.schemaVersion -ne 1) { throw 'Unsupported worker footer schema' }
    foreach ($field in 'pid','incarnation') {
        Assert-ObservationNumber $Worker[$field] "reviewed worker $field" 1
        Assert-ObservationNumber $end[$field] "worker footer $field" 1
        if ($end[$field] -ne $Worker[$field]) { throw "Worker footer differs in $field" }
    }
    $completions=@(for ($index=0;$index -lt $Rows.Count-1;$index++) {
        $row=$Rows[$index]
        if ($row.kind -cne 'worker_completion') { throw 'Unexpected row before final worker footer' }
        $row
    })
    Assert-ObservationSequence $completions $end.attemptedRecords $end.writtenRecords $end.droppedRecords
    return ,$completions
}

function Assert-SH29Closure($Record,[string]$Label) {
    if ($Record.Complete -isnot [bool] -or !$Record.Complete -or
        ($Record.Dropped -isnot [long] -and $Record.Dropped -isnot [int]) -or $Record.Dropped -ne 0) {
        throw "$Label has no complete loss-free capture"
    }
}

function New-SH29Leg([string]$Leg,[Collections.IDictionary]$Files) {
    foreach ($name in 'Manifest','References','Launch','Authority','Worker','A','B') {
        $entry=$Files[$name]
        if ($entry -isnot [Collections.IDictionary] -or $entry.Path -isnot [string] -or
            !$entry.Path -or $entry.Sha256 -isnot [string] -or $entry.Sha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
            !(Test-Path -LiteralPath $entry.Path -PathType Leaf)) {
            throw "$Leg missing closed $name file or independent SHA256"
        }
    }
    $meta=@{}
    foreach ($key in 'Manifest','References','Launch') {
        $meta[$key]=Read-EV47PinnedDocument $Files[$key].Path $Files[$key].Sha256 "$Leg $key"
    }
    $plan=$meta.Manifest
    $refs=$meta.References
    $launch=$meta.Launch
    $raw=@{}
    foreach ($role in 'Authority','Worker','A','B') {
        $origin=$launch.Origins[$role]
        Assert-SH29Closure $origin "$Leg $role"
        if ($origin.Sha256 -cne $Files[$role].Sha256 -or $plan.Originals[$role] -cne $origin.Sha256 -or
            $refs.Originals[$role] -cne $origin.Sha256) { throw "$Leg $role original pin mismatch" }
        $raw[$role]=Read-SH29Lines $Files[$role] $role
    }
    $eligibility=@{}
    if ($launch.Offers -isnot [array] -or $launch.Offers.Count -ne 5) { throw "$Leg requires five reviewed offers" }
    for ($i=0;$i -lt 5;$i++) {
        $offer=$launch.Offers[$i]
        $tick=[long]$plan.Anchor+$i
        foreach ($field in 'EligibleTick','TargetTick','QASourceTick','LastOfferConfirmedTick') {
            if ($offer[$field] -isnot [int] -and $offer[$field] -isnot [long]) { throw "$Leg missing numeric offer $field" }
        }
        if ($offer.Action -cne 'right' -or $offer.QASourceTick -ne $tick -or
            $offer.LastOfferConfirmedTick -ne $tick -or $offer.TargetTick -ne ($tick+12) -or
            $offer.EligibleTick -ne ($tick-4)) { throw "$Leg offer $i timeline mismatch" }
        $eligibility.Add([string]$offer.TargetTick,$offer.EligibleTick)
    }
    $bundle=@{Leg=$Leg;EligibilityByTarget=$eligibility;AuthorityCapture=$raw.Authority}
    foreach ($key in 'Profile','Feature','ProtocolSchema','SegmentAnchorTick','Launcher','Origins','Identity') {
        $bundle[$key]=$launch[$key]
    }
    foreach ($role in 'A','B','Worker') {
        $key=if ($role -ceq 'Worker') {'Worker'} else {"Client$role"}
        $info=$launch[$key]
        Assert-SH29Closure $info "$Leg $key"
        if (($info.Exit -isnot [long] -and $info.Exit -isnot [int]) -or $info.Exit -ne 0) { throw "$Leg $key lacks a clean exit" }
        if ($role -ceq 'Worker') {
            $completions=Read-SH29WorkerCompletions $raw.Worker $info
            $bundle.WorkerStreams=@(($info + @{rows=$completions}))
        }
        else { $bundle[$key]=$info + @{Lines=[string[]]$raw[$role]} }
    }
    foreach ($field in 'written','attempted','droppedRecords','incompleteTicks','workerTelemetryDrops','lastTick') {
        $value=$raw.Authority[-1][$field]
        if ($value -isnot [int] -and $value -isnot [long]) { throw "$Leg missing host footer $field" }
    }
    $bundle.OriginalLogs=@{A=[IO.Path]::GetFileName($Files.A.Path);B=[IO.Path]::GetFileName($Files.B.Path)}
    foreach ($role in 'A','B') { $null=Get-SH32Admission $bundle $role }
    $params=Get-EV47ProjectionInputs $plan $refs $bundle $Leg
    $projection=Read-RP21GameplayLeg @params
    @{Manifest=$plan;References=$refs;Bundle=$bundle;Projection=$projection}
}

# Compare TB51's retained EV57 prefix with the independently read closed journal.
# AuthorityClosed can change when the footer is appended.
function Assert-SH31RetainedFinish($Bundle,$Witness) {
    $prior=$Bundle.Launcher.observedFinish
    if ($prior -isnot [Collections.IDictionary]) { throw 'Missing reviewed launcher observedFinish' }
    $closed=$Witness.HostFinish
    foreach ($field in 'Run','Session','HostProcess','Tick','FinalTick','SourceSequence','LaneCommitSequence') {
        if (!(Test-LiveTrialOccurrenceNumber $prior[$field]) -or
            !(Test-LiveTrialOccurrenceNumber $closed[$field]) -or $prior[$field] -ne $closed[$field]) {
            throw "Selected finish differs in $field"
        }
    }
    foreach ($field in 'Kind','Leg','Mode','Result') {
        if ($prior[$field] -isnot [string] -or $prior[$field] -cne $closed[$field]) {
            throw "Selected finish differs in $field"
        }
    }
}

function Confirm-SH29Leg($part) {
    $plan=$part.Manifest
    $refs=$part.References
    $bundle=$part.Bundle
    $projection=$part.Projection
    $leg=$bundle.Leg
    $witness=Read-SH29Witness $bundle
    if (!$witness) { throw "$leg unavailable: Missing selected Host finish" }
    if ($witness.Unavailable) { throw "$leg unavailable: $($witness.Unavailable)" }
    Assert-SH31RetainedFinish $bundle $witness
    Assert-SH32Baselines $bundle $plan
    $status=Assert-LiveTrialOccurrenceClosure -Projection $projection -AuthorityCapture $bundle.AuthorityCapture -ClientA $bundle.ClientA -ClientB $bundle.ClientB -Identity $bundle.Identity -SegmentAnchorTick $bundle.SegmentAnchorTick -Witness $witness
    if ($status.Status -cne 'proved') { throw "$leg unavailable: $($status.Reason)" }
    $capture=ConvertTo-EV47Capture $projection $plan $bundle.Origins $Leg
    $original=Get-EV47TrialRows $bundle.AuthorityCapture $Leg
    Add-EV47TrialSourceFields $capture $original $Leg
    Assert-EV47AppliedMotion $capture $bundle.AuthorityCapture $refs.AppliedMotion $plan $Leg
    $capture
}

function New-SH29GameplayTuple([Collections.IDictionary]$Legs,[string]$OutputDirectory) {
    $ErrorActionPreference='Stop'
    if ($Legs.Count -ne 2 -or !$Legs.zero -or !$Legs.impaired) { throw 'Require two closed legs' }
    $docs=@{Manifest=@{};References=@{}}
    $captures=@{}
    $result=@{Paths=@{};CandidateSha256=@{};Projections=@{};Bundles=@{}}
    foreach ($leg in 'zero','impaired') {
        $part=New-SH29Leg $leg $Legs[$leg]
        $captures[$leg]=Confirm-SH29Leg $part
        $docs.Manifest[$leg]=$part.Manifest
        $docs.References[$leg]=$part.References
        $docs[$leg]=$part.Bundle
        $result.Bundles[$leg]=$part.Bundle
        $result.Projections[$leg]=$part.Projection
    }
    if ($docs.Manifest.zero.Run -eq $docs.Manifest.impaired.Run) { throw 'Reused run across legs' }
    $comparison=Compare-QA9Gameplay -Manifest $docs.Manifest -Captures $captures -ObservedReferences $docs.References
    if ($comparison.Result -cne 'pass') { throw 'Incomplete independent comparison' }
    $folder=New-Item -ItemType Directory -Path $OutputDirectory -ErrorAction Stop
    foreach ($key in 'Manifest','References','zero','impaired') {
        $path=Join-Path $folder.FullName "$key.json"
        $json=ConvertTo-Json -InputObject $docs[$key] -Depth 80 -Compress -WarningAction Stop
        $stream=[IO.File]::Open($path,[IO.FileMode]::CreateNew)
        try { $stream.Write([Text.Encoding]::UTF8.GetBytes($json)) } finally { $stream.Dispose() }
        $result.Paths[$key]=$path
        $result.CandidateSha256[$key]=(Get-FileHash -LiteralPath $path).Hash
    }
    # Independent reviewers supply ReviewedSha256 to EV50, never this candidate table.
    return $result
}

function Get-SH32Admission($Bundle,$Role) {
    $client=$Bundle["Client$Role"]
    $rows=@($Bundle.AuthorityCapture | Where-Object { $_.kind -ceq 'admittedPeer' -and $_.epoch -eq $client.Epoch })
    if ($rows.Count -ne 1) { throw "$Role missing or duplicate admission" }
    $a=$rows[0]
    foreach ($key in 'epoch','player','peer') {
        if (!(Test-LiveTrialOccurrenceNumber $a[$key]) -or $a[$key] -ne $client[$key]) { throw "$Role admission identity" }
    }
    if (!(Test-LiveTrialOccurrenceNumber $a.tick) -or $a.tick -ge ($Bundle.SegmentAnchorTick-4)) { throw "$Role admission tick" }
    $a
}

function Assert-SH32Fields($Source,$Expected,$Label) {
    if ($Source -isnot [Collections.IDictionary]) { throw "Missing $Label" }
    foreach ($key in $Expected.Keys) {
        $v=$Source[$key]
        if ($Expected[$key] -is [string]) {
            if ($v -isnot [string] -or $v -cne $Expected[$key]) { throw "$Label $key" }
        } elseif (!(Test-LiveTrialOccurrenceNumber $v) -or $v -ne $Expected[$key]) { throw "$Label $key" }
    }
}

function Assert-SH32Baselines($Bundle,$Plan) {
    foreach ($role in 'A','B') {
        $client=$Bundle["Client$role"]
        $a=Get-SH32Admission $Bundle $role
        $b=(Read-ObservationClient $client.Lines).baseline
        $proof=$Bundle.Launcher.Baselines[$role]
        $log=$Bundle.OriginalLogs[$role]
        $offset=if ($role -ceq 'A') {20} else {784}
        $owner=if ($role -ceq 'B') {$Bundle.ClientA.Player} else {$null}
        Assert-SH32Fields $proof.Record @{role=$role;attempt=1;identity=$client.Process;log=$log;baselineEpoch=$client.Epoch} "$role registration"
        Assert-SH32Fields $proof.Header @{kind='capture';schemaVersion=1;role='client';runId=$client.Run;sessionId=$client.Session;process=$client.Process} "$role checkpoint"
        Assert-SH32Fields $proof.Phase @{signal="supplemental-$($role.ToLowerInvariant())-baseline";role=$role;attempt=1;process=$client.Process;log=$log;line=$b.line;tick=$b.tick;epoch=$client.Epoch} "$role phase"
        if ($b.epoch -ne $client.Epoch -or $b.bodyId -cne [string]$Plan.Body -or
            $b.tick -lt $a.tick -or $b.tick -gt ($Bundle.SegmentAnchorTick-812+$offset) -or
            ($b.positionMm -join ',') -cne '-100,0,0' -or $b.contacts -ne 0 -or [string]$b.owner -cne [string]$owner) {
            throw "$role selected baseline"
        }
        $rows=@($Bundle.AuthorityCapture | Where-Object {
            $_.kind -ceq 'publishState' -and $_.peer -eq $client.Peer -and $_.epoch -eq $b.epoch -and $_.tick -eq $b.tick
        })
        if ($rows.Count -ne 1) { throw "$role baseline publication count" }
        $pub=$rows[0]
        Assert-SH32Fields $pub @{peer=$client.Peer;epoch=$b.epoch;tick=$b.tick} "$role publication"
        $state=$pub.state
        Assert-SH32Fields $state @{bodyId=$Plan.Body} "$role state"
        if (!(Test-LiveTrialOccurrenceNumber $a.sequence) -or !(Test-LiveTrialOccurrenceNumber $pub.sequence) -or
            $a.sequence -ge $pub.sequence -or !$state.Contains('owner') -or
            ($null -ne $state.owner -and !(Test-LiveTrialOccurrenceNumber $state.owner)) -or $state.owner -ne $owner -or
            !(Test-LiveTrialOccurrenceNumber $state.revision 0) -or $state.revision -ne $b.revision -or
            !(Test-LiveTrialOccurrenceNumber $state.contacts 0) -or $state.contacts -ne $b.contacts -or
            $state.positionMm -isnot [array] -or $state.positionMm.Count -ne 3) { throw "$role baseline state" }
        for ($i=0;$i -lt 3;$i++) {
            $v=$state.positionMm[$i]
            if (($v -isnot [int] -and $v -isnot [long]) -or $v -ne $b.positionMm[$i]) { throw "$role baseline position" }
        }
    }
}
