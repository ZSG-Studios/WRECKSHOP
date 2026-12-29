#Requires -Version 7.2
. "$PSScriptRoot/observations.ps1"

function Read-ObservationLog([string] $Directory, [string] $Name) {
    if ($Name -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9.-]{0,127}\z' -or $Name.EndsWith('.')) {
        throw 'Expected an observation log basename'
    }
    $path = Join-Path $Directory $Name
    $item = Get-Item -LiteralPath $path -Force -ErrorAction Stop
    if ($item.PSIsContainer -or $item.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {
        throw 'Expected an ordinary observation log'
    }
    $stream = [IO.File]::Open($path, 'Open', 'Read', 'Read')
    try {
        if (!$stream.Length -or $stream.Length -gt 67108864) { throw 'Invalid observation log length' }
        [void]$stream.Seek(-1, 'End')
        if ($stream.ReadByte() -ne 10) { throw 'Incomplete observation log line' }
        $stream.Position = 0
        $reader = [IO.StreamReader]::new($stream, [Text.UTF8Encoding]::new($false,$true))
        try {
            while ($null -ne ($line = $reader.ReadLine())) {
                if ($line.Length -gt 65536) { throw 'Oversized observation line' }
                $line
            }
        } finally { $reader.Dispose() }
    } finally { $stream.Dispose() }
}

function Read-ObservationJson([string[]] $Lines) {
    foreach ($line in $Lines) {
        try { $row = ConvertFrom-Json -InputObject $line -AsHashtable -Depth 16 -ErrorAction Stop }
        catch { throw 'Invalid producer JSON line' }
        if ($row -isnot [System.Collections.IDictionary]) { throw 'Expected an observation object' }
        $row
    }
}

function Assert-ObservationSequence([object[]] $Rows, $Attempted, $Written, $Drops) {
    foreach ($value in $Attempted,$Written,$Drops) {
        Assert-ObservationNumber $value 'producer accounting'
    }
    if ($Attempted -ne $Rows.Count -or $Written -ne $Rows.Count -or $Drops -ne 0) {
        throw 'Incomplete producer accounting'
    }
    for ($index = 0; $index -lt $Rows.Count; $index++) {
        Assert-ObservationNumber $Rows[$index].sequence 'producer sequence' 1
        if ($Rows[$index].sequence -ne $index + 1) { throw 'Missing or repeated producer sequence' }
    }
}

function Read-ObservedWorkerReplyValues($Row, [string] $Process) {
    $fields = @('direction','steps','hits','contactAck')
    $present = @($fields | Where-Object { $Row.Contains($_) })
    if (!$present.Count) { return }
    if ($present.Count -ne $fields.Count -or $Row.outcome -cne 'reply') {
        throw 'Incomplete worker reply values or values on a nonreply'
    }
    foreach ($field in 'sequence','pid','incarnation') {
        Assert-ObservationNumber $Row[$field] "worker reply $field" 1
    }
    Assert-ObservationNumber $Row.direction 'returned worker direction' ([int]::MinValue)
    if ($Row.direction -gt [int]::MaxValue) { throw 'Returned worker direction exceeds i32' }
    foreach ($field in 'steps','hits','contactAck') {
        Assert-ObservationNumber $Row[$field] "returned worker $field"
        if ($Row[$field] -gt [uint32]::MaxValue) { throw "Returned worker $field exceeds u32" }
    }
    [ordered]@{
        process=$Process; sourceSequence=$Row.sequence; pid=$Row.pid; incarnation=$Row.incarnation
        requestId=$Row.requestId; requestTick=$Row.requestTick
        direction=$Row.direction; steps=$Row.steps; hits=$Row.hits; contactAck=$Row.contactAck
    }
}

function Read-ObservedValidatedWorkerReply($Row, [string] $Process) {
    foreach ($field in 'sequence','tick','requestId','incarnation') {
        Assert-ObservationNumber $Row[$field] "validated worker reply $field" 1
    }
    Assert-ObservationNumber $Row.direction 'validated worker direction' -1
    if ($Row.direction -gt 1 -or $Row.contactAck -isnot [bool] -or !$Row.Contains('contact')) {
        throw 'Invalid validated worker direction or contact acknowledgement shape'
    }
    $contact = $null
    if ($null -ne $Row.contact) {
        if (!$Row.contactAck -or $Row.contact -isnot [System.Collections.IDictionary] -or $Row.contact.Count -ne 3) {
            throw 'Invalid validated worker contact lineage'
        }
        foreach ($field in 'bodyId','beginTick','cueId') {
            Assert-ObservationNumber $Row.contact[$field] "validated worker contact $field" 1
        }
        if ($Row.contact.beginTick -ge $Row.tick) { throw 'Validated worker contact does not follow physical begin' }
        $contact = [ordered]@{
            bodyId=$Row.contact.bodyId; beginTick=$Row.contact.beginTick; cueId=$Row.contact.cueId
        }
    }
    [ordered]@{
        process=$Process; sourceSequence=$Row.sequence; tick=$Row.tick; requestId=$Row.requestId
        incarnation=$Row.incarnation; direction=$Row.direction; contactAck=$Row.contactAck; contact=$contact
    }
}

function Read-ObservationClient([string[]] $Lines) {
    $snapshots = @{}
    $cues = [Collections.Generic.List[object]]::new()
    $baseline = $null
    $view = $null
    $previousTick = -1
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $line = $Lines[$i]
        if ($line.StartsWith('client_observation ',[StringComparison]::Ordinal)) {
            if ($line -cnotmatch '\Aclient_observation local_us=[0-9]+ epoch=([0-9]+) tick=([0-9]+) body_id=([0-9]+) position_mm=\[(-?[0-9]+), (-?[0-9]+), (-?[0-9]+)\] owner=(?:None|Some\(([0-9]+)\)) revision=([0-9]+) contacts=([0-9]+) baseline=(true|false)\z') {
                throw 'Malformed client snapshot'
            }
            $row = @{
                epoch=[long]$Matches[1]; tick=[long]$Matches[2]; bodyId=$Matches[3]
                positionMm=@([int]$Matches[4],[int]$Matches[5],[int]$Matches[6]); owner=$Matches[7]
                revision=[long]$Matches[8]; contacts=[long]$Matches[9]; baseline=$Matches[10] -ceq 'true'; line=$i+1
            }
            if (!$baseline) {
                if (!$row.baseline -or $row.epoch -lt 1) { throw 'Missing first client baseline' }
                $baseline = $row
            } elseif ($row.epoch -ne $baseline.epoch -or $row.baseline) { throw 'Unexpected client baseline or epoch change' }
            if ($row.tick -le $previousTick) { throw 'Repeated or unordered client observation' }
            $snapshots[[string]$row.tick] = $row
            $previousTick = $row.tick
        } elseif ($line.StartsWith('client_view ',[StringComparison]::Ordinal)) {
            if ($line -cnotmatch '\Aclient_view phase=movement local_us=[0-9]+ epoch=([0-9]+) tick=([0-9]+) body_id=([0-9]+)\z' -or $view) {
                throw 'Malformed or duplicate client movement view'
            }
            $view = @{ epoch=[long]$Matches[1]; tick=[long]$Matches[2]; bodyId=$Matches[3] }
        } elseif ($line.StartsWith('client_cue ',[StringComparison]::Ordinal)) {
            if ($line -cnotmatch '\Aclient_cue local_us=[0-9]+ epoch=([0-9]+) tick=([0-9]+) id=([0-9]+)\z' -or
                !$baseline -or [long]$Matches[1] -ne $baseline.epoch -or [long]$Matches[2] -gt $previousTick) {
                throw 'Malformed or uncorrelated client cue'
            }
            $cues.Add(@{ tick=[long]$Matches[2]; id=$Matches[3]; deliveredThrough=$previousTick })
        }
    }
    if (!$baseline) { throw 'Missing client snapshots' }
    $shown = if ($view) { $snapshots[[string]$view.tick] }
    if (!$shown -or $view.epoch -ne $baseline.epoch -or $shown.bodyId -cne $view.bodyId) {
        throw 'Missing client movement view or matching confirmed snapshot'
    }
    @{ snapshots=$snapshots; cues=$cues; baseline=$baseline; cueOffset=0; view=$view }
}

function Get-ObservationOwner($Raw, $Actors) {
    if ($null -eq $Raw -or $Raw -ceq '') { return 'none' }
    $key = [string]$Raw
    if (!$Actors.ContainsKey($key)) { throw 'Owner has no observed actor binding' }
    $Actors[$key]
}

function Test-ObservedWorkerCommit($Event, $Row, $Lane) {
    $commit = $Lane[[string]$Event.tick]
    $Row.outcome -ceq 'reply' -and $Event.outcome -ceq 'reply' -and
        [string]$Event.returnedRequestId -ceq $Row.requestId -and $Event.returnedIncarnation -eq $Row.incarnation -and
        $commit -and [string]$commit.requestId -ceq $Row.requestId -and
        $null -ne $commit.beforeXMm -and $null -ne $commit.afterXMm -and $commit.beforeXMm -ne $commit.afterXMm
}

function Test-LiveNativeSnapshot($Before, $After) {
    $Before -and $After -and $Before.positionMm.Count -eq 3 -and $After.positionMm.Count -eq 3 -and
        [string]$Before.bodyId -ceq [string]$After.bodyId -and
        ($Before.positionMm -join '|') -ceq ($After.positionMm -join '|') -and
        [string]$Before.owner -ceq [string]$After.owner -and $Before.contacts -eq $After.contacts -and
        $Before.revision -eq $After.revision
}

function Get-ObservedNativeControlPointer($Entry, [int] $Ordinal) {
    $path = $Entry.receiptPath
    if ($Ordinal -le 0 -or $path -isnot [string] -or
        $path -cnotmatch '\A(connection-evidence(?:-[0-9a-f]{32})?)/(control-([1-9][0-9]*)\.json)\z' -or
        $Matches[3] -cne [string]$Ordinal) {
        throw 'Bound native control receipt path differs from its producer contract'
    }
    $directory = $Matches[1]
    if ($Entry.receiptSha256 -isnot [string] -or $Entry.receiptSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        $Entry.evidenceId -isnot [string] -or $Entry.evidenceId -cne "$path@$($Entry.receiptSha256)") {
        throw 'Bound native control receipt pointer differs from its pinned path and hash'
    }
    @{path=$path; directory=$directory}
}
function Join-LiveNativeControlObservation($Launcher, $Plan, $HostRecord, $Expected, $Ticks, $Lane, $Clients,
    $Recipients, $Publications, $HostCues, $HostWorker, [string[]] $Lines) {
    $scopes = @{
        'addon-disabled'='nativeHostOperation'; 'movement-denied'='nativeHostOperation'
        'position-hidden'='nativeHostOperation'; 'contact-hidden'='nativeHostOperation'; 'grants-restored'='nativeHostOperation'
        'expired-generation'='armedHostValidatorFixture'; 'bad-second-command'='armedHostValidatorFixture'
        'bad-worker-reply'='armedHostValidatorFixture'; 'worker-interrupted'='armedOwnedWorkerLoss'
        'fresh-worker-control'='recoveryReady'
    }
    $steps = @($Plan.Steps | Where-Object Action -CEQ 'Control')
    $controls = @{}
    $ordinal = 0
    foreach ($step in $steps) {
        $ordinal++
        $name = $step.Control
        $entries = @($Launcher.controls | Where-Object name -CEQ $name)
        if ($name -cnotin $scopes.Keys -or $entries.Count -ne 1 -or $controls.ContainsKey($name)) {
            throw 'Missing, duplicate or unrelated planned native control receipt'
        }
        $entry = $entries[0]
        $pointer = Get-ObservedNativeControlPointer $entry $ordinal
        $path = $pointer.path
        $nativeId = "host-control-$($HostRecord.pid)-$ordinal-$($entry.tick)"
        if ($entry.scope -cne $scopes[$name] -or $entry.receiptPath -cne $path -or
            $entry.receiptSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or $entry.evidenceId -cne "$path@$($entry.receiptSha256)" -or
            $entry.nativeEvidenceId -cne $nativeId -or
            $entry.role -cne 'Host' -or $entry.attempt -ne $HostRecord.attempt -or $entry.process -ne $HostRecord.identity -or
            $entry.serverPid -ne $HostRecord.pid -or $entry.requestOrdinal -ne $ordinal -or $entry.beforeTick -ne $step.BeforeTick -or
            !$Ticks.ContainsKey($name) -or $entry.notBeforeTick -le 0 -or $entry.tick -lt $entry.notBeforeTick -or
            $entry.tick -ge $entry.beforeTick -or $entry.beforeTick -gt $Ticks[$name]) {
            throw "Bound native control receipt differs for $name"
        }
        $controls[$name] = $entry
    }
    if (@($Launcher.controls).Count -ne $controls.Count) { throw 'Unrelated native control receipt' }

    $observations = @{}
    $identities = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    for ($index = 0; $index -lt $Lines.Count; $index++) {
        $line = $Lines[$index]
        if (!$line.StartsWith('host_validator_fixture ', [StringComparison]::Ordinal)) { continue }
        if ($line -cmatch '\Ahost_validator_fixture control=(expired-generation) tick=([1-9][0-9]*) target=([1-9][0-9]*) sequence=([1-9][0-9]*) refusal=Some\(Stale\)\z') {
            $event = @{control=$Matches[1]; tick=[long]$Matches[2]; targetTick=[long]$Matches[3]; inputSequence=[long]$Matches[4]; refusal='Stale'}
            $key = "$($event.control)/$($event.inputSequence)"
        } elseif ($line -cmatch '\Ahost_validator_fixture control=(bad-second-command|bad-worker-reply) tick=([1-9][0-9]*) request=([1-9][0-9]*) refusal=Reply unchanged=true\z') {
            $event = @{control=$Matches[1]; tick=[long]$Matches[2]; requestId=[long]$Matches[3]; refusal='Reply'}
            $key = "worker/$($event.requestId)"
        } else {
            throw 'Malformed or unconfirmed host validator fixture rejection'
        }
        $name = $event.control
        $entry = $controls[$name]
        if (!$entry -or !$identities.Add($key) -or $event.tick -lt $entry.tick -or $event.tick -gt $Ticks[$name] -or
            ($event.targetTick -and ($event.targetTick -lt $entry.notBeforeTick -or $event.targetTick -gt $Ticks[$name]))) {
            throw 'Duplicate or out-of-window host validator fixture outcome'
        }
        if ($event.requestId) {
            $exchange = $HostWorker["$($entry.workerIncarnation)/$($event.requestId)"]
            if (!$exchange -or $exchange.tick -ne $event.tick -or $exchange.outcome -cne 'reply' -or
                $exchange.returnedRequestId -ne $event.requestId -or $exchange.returnedIncarnation -ne $exchange.incarnation) {
                throw 'Host validator copy lacks its ordinary worker exchange counterpart'
            }
            $event.workerExchangeSequence = $exchange.sequence
        }
        $event.line = $index + 1
        if (!$observations.ContainsKey($name)) { $observations[$name] = [Collections.Generic.List[object]]::new() }
        $observations[$name].Add($event)
    }

    $previous = $null
    foreach ($sample in $Expected.Samples) {
        $name = $sample.Id
        if ($controls[$name].scope -ceq 'armedHostValidatorFixture') {
            if (!$previous -or !$observations.ContainsKey($name)) { throw "Missing actual host validator fixture outcome for $name" }
            $start = $Ticks[$previous.Id]
            $end = $Ticks[$name]
            $baseline = $Lane[[string]$start].snapshot
            foreach ($event in $observations[$name]) {
                if ($event.tick -le $start -or ($event.targetTick -and $event.targetTick -le $start)) {
                    throw "Host validator fixture precedes its observed baseline for $name"
                }
            }
            for ($tick = $start + 1; $tick -le $end; $tick++) {
                $commit = $Lane[[string]$tick]
                if (!(Test-LiveNativeSnapshot $baseline $commit.snapshot) -or $null -eq $commit.beforeXMm -or
                    $null -eq $commit.afterXMm -or $commit.beforeXMm -ne $commit.afterXMm) {
                    throw "Authority changed during host validator fixture $name"
                }
            }
            if (@($HostCues | Where-Object { $_.tick -gt $start -and $_.tick -le $end }).Count) {
                throw "Authority emitted a cue during host validator fixture $name"
            }
            if (!$sample.To) { throw "Host validator fixture lacks frozen recipients for $name" }
            foreach ($recipient in $sample.To) {
                $client = $Clients[$Recipients[$recipient]]
                $peer = $client.binding.peer
                $epoch = $client.binding.epoch
                foreach ($tick in $start,$end) {
                    if (!(Test-LiveNativeSnapshot $baseline $client.snapshots[[string]$tick]) -or
                        !(Test-LiveNativeSnapshot $baseline $Publications["$peer/$epoch/$tick"])) {
                        throw "Recipient disagrees with unchanged host validator state for $name"
                    }
                }
                if (@($client.cues | Where-Object { $_.tick -gt $start -and $_.tick -le $end }).Count) {
                    throw "Recipient observed a cue during host validator fixture $name"
                }
            }
        }
        $previous = $sample
    }
    foreach ($step in $steps) {
        $entry = $controls[$step.Control]
        [ordered]@{
            control=$entry.name; scope=$entry.scope; receiptSha256=$entry.receiptSha256
            hostProcess=$HostRecord.identity; receiptOrdinal=$entry.requestOrdinal; armedTick=$entry.tick
            observations=@(if ($observations.ContainsKey($entry.name)) { $observations[$entry.name].ToArray() })
        }
    }
}

function Assert-LiveAppliedLaneInput($Row, [object[]] $Rows, $Admissions, $Lane, [Collections.Generic.HashSet[long]] $AppliedOrdinals) {
    foreach ($field in 'sequence','peer','epoch','player','inputSequence','targetTick','collectOrdinal','collectedRef','commitRef','tick','bodyId') {
        Assert-ObservationNumber $Row[$field] "applied lane input $field" 1
    }
    if ($Row.collectedRef -ge $Row.commitRef -or $Row.commitRef -ge $Row.sequence -or $Row.sequence -gt $Rows.Count) {
        throw 'Applied lane input references are unordered or outside the journal'
    }

    $collect = $Rows[$Row.collectedRef-1]
    $commit = $Rows[$Row.commitRef-1]
    $prior = $Lane[[string]($Row.tick-1)]
    $actor = $Admissions[[string]$Row.epoch]
    if ($collect.kind -cne 'host_input_collected' -or $collect.sequence -ne $Row.collectedRef -or
        $commit.kind -cne 'laneCommit' -or $commit.sequence -ne $Row.commitRef -or
        $commit.tick -ne $Row.tick -or $commit.sequence -ne $Lane[[string]$Row.tick].sequence -or
        $commit.snapshot.bodyId -ne $Row.bodyId -or $prior.snapshot.bodyId -ne $Row.bodyId -or
        $Row.targetTick -ne $Row.tick -or !$actor -or $actor.Count -ne 1 -or
        $actor[0].peer -ne $Row.peer -or $actor[0].player -ne $Row.player -or
        $actor[0].sequence -ge $collect.sequence) {
        throw 'Applied lane input lacks its exact Collect, admission or committed state'
    }
    foreach ($field in 'peer','epoch','player','inputSequence','targetTick','collectOrdinal') {
        Assert-ObservationNumber $collect[$field] "source Collect $field" 1
        if ($collect[$field] -ne $Row[$field]) { throw "Applied lane input changed source Collect $field" }
    }
    Assert-ObservationNumber $collect.collectedTick 'source Collect tick' 1
    if ($collect.action -cne $Row.action -or $collect.collectedTick -gt $Row.tick) {
        throw 'Applied lane input differs from collected action or tick'
    }

    switch -CaseSensitive ($Row.action) {
        take {
            foreach ($field in 'beforeRevision','afterRevision') {
                Assert-ObservationNumber $Row[$field] "applied take $field"
            }
            if (!$Row.Contains('beforeOwner')) { throw 'Applied take lacks a before owner field' }
            if ($null -ne $Row.beforeOwner) {
                Assert-ObservationNumber $Row.beforeOwner 'applied take before owner' 1
            }
            Assert-ObservationNumber $Row.afterOwner 'applied take after owner' 1
            if ($Row.Contains('requestId') -or
                $Row.beforeOwner -ne $prior.snapshot.owner -or $Row.beforeRevision -ne $prior.snapshot.revision -or
                $Row.beforeOwner -eq $Row.afterOwner -or $Row.afterOwner -ne $Row.player -or
                $Row.afterOwner -ne $commit.snapshot.owner -or $Row.afterRevision -ne $commit.snapshot.revision -or
                $Row.beforeRevision -ge $Row.afterRevision) {
                throw 'Applied take differs from observed ownership transition'
            }
        }
        { $_ -cin 'left','right' } {
            Assert-ObservationNumber $Row.requestId 'applied motion request' 1
            foreach ($field in 'beforeXMm','afterXMm') {
                Assert-ObservationNumber $Row[$field] "applied motion $field" ([int]::MinValue)
            }
            $direction = if ($Row.action -ceq 'right') { 1 } else { -1 }
            if ($commit.requestId -ne $Row.requestId -or $commit.committedDirection -ne $direction -or
                $commit.beforeXMm -ne $Row.beforeXMm -or $commit.afterXMm -ne $Row.afterXMm -or
                $prior.snapshot.positionMm[0] -ne $Row.beforeXMm -or $commit.snapshot.positionMm[0] -ne $Row.afterXMm -or
                ($Row.afterXMm - $Row.beforeXMm) * $direction -le 0) {
                throw 'Applied motion differs from observed displacement and request'
            }
        }
        default { throw 'Unknown applied lane input action' }
    }
    if (!$AppliedOrdinals.Add([long]$Row.collectOrdinal)) { throw 'Repeated applied Collect ordinal' }
}

function Read-LiveClientCheckpointHeader([string] $LogDirectory, $Record) {
    $intentionalCrash = $Record.role -ceq 'BClean' -and $Record.attempt -eq 2 -and
        $Record.stop -ceq 'Crash' -and $Record.stopDiagnostics.verdict -ceq 'crash-exit' -and $null -ne $Record.exit
    if (!$intentionalCrash) {
        return @(Read-ObservationLog $LogDirectory $Record.trace | Select-Object -First 1)
    }
    # Only the original complete identity header is consumed for the scripted
    # crash. Its timing footer and any clipped tail remain outside this proof.
    $name = $Record.trace
    if ($name -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9.-]{0,127}\z' -or $name.EndsWith('.')) {
        throw 'Expected an observation log basename'
    }
    $item = Get-Item -LiteralPath (Join-Path $LogDirectory $name) -Force -ErrorAction Stop
    if ($item -isnot [IO.FileInfo] -or $item.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {
        throw 'Expected an ordinary observation log'
    }
    $stream = [IO.File]::Open($item.FullName, 'Open', 'Read', 'Read')
    try {
        if (!$stream.Length -or $stream.Length -gt 67108864) { throw 'Invalid observation log length' }
        $head = [IO.BinaryReader]::new($stream).ReadBytes(65538)
        $newline = [Array]::IndexOf($head, [byte]10)
        if ($newline -lt 1 -or $newline -gt 65537) { throw 'Incomplete intentional-crash capture header' }
        [Text.UTF8Encoding]::new($false,$true).GetString($head,0,$newline).TrimStart([char]0xfeff).TrimEnd([char]13)
    } finally { $stream.Dispose() }
}

function Assert-LiveHostCheckpointSource($Phase, $Record, [object[]] $Journal, [string[]] $Timing, $Commit) {
    if ($Record.authority -ceq "$($Record.trace).authority.jsonl" -and $Phase.log -ceq $Record.authority) {
        if ($Phase.line -lt 2 -or $Phase.line -ge $Journal.Count) { throw 'Missing authority journal checkpoint line' }
        $observed = $Journal[$Phase.line-1]
        if ($observed.kind -cne 'laneCommit' -or $observed.tick -ne $Phase.tick -or
            $observed.sequence -ne $Commit.sequence) {
            throw 'Checkpoint does not match the exact authority journal source line'
        }
    } elseif (!$Record.authority -and $Phase.log -ceq $Record.trace) {
        if ($Phase.line -lt 2 -or $Phase.line -gt $Timing.Count) { throw 'Missing authority checkpoint source line' }
        $observed = @(Read-ObservationJson @($Timing[$Phase.line-1]))
        if ($observed[0].kind -cne 'tick' -or $observed[0].tick -ne $Phase.tick) {
            throw 'Checkpoint does not match the authority source line'
        }
    } else { throw 'Checkpoint cites the wrong producer log' }
}


function Confirm-LiveSplitDisplayRestoration($Anchor, $Controls, $Applied, $Clients, $Expected) {
    $recipientCount = 0
    foreach ($sample in $Expected.Samples) { $recipientCount += @($sample.To).Count }
    if ($Expected.Samples.Count -ne 25 -or $recipientCount -ne 44) {
        throw 'Split Full display requires the original 25/44 checkpoint inventory'
    }
    $restore = @($Controls | Where-Object control -CEQ 'grants-restored')
    $target = $Anchor + 1280
    if ($restore.Count -ne 1 -or $restore[0].scope -cne 'nativeHostOperation' -or
        $restore[0].receiptOrdinal -ne 3 -or $restore[0].armedTick -le $Anchor + 1214 -or
        $restore[0].armedTick -ge $target -or @($Controls | Where-Object control -CIn 'position-hidden','contact-hidden').Count) {
        throw 'Missing exact observed split Full movement restoration'
    }

    # The ordinary trace has already checked the exact Collect, applied event and commit chain.
    $motion = @($Applied | Where-Object tick -EQ $target)
    $b = $Clients.B.binding
    if ($motion.Count -ne 1 -or !$b -or $motion[0].peer -ne $b.peer -or $motion[0].epoch -ne $b.epoch -or
        $motion[0].player -ne $b.player -or $motion[0].action -cne 'right' -or
        $motion[0].beforeXMm -ne -90 -or $motion[0].afterXMm -ne -80) {
        throw 'Missing original B movement after split Full restoration'
    }
    [ordered]@{
        ControlReceiptOrdinal=$restore[0].receiptOrdinal
        ControlReceiptSha256=$restore[0].receiptSha256
        ArmedTick=$restore[0].armedTick
        AppliedTick=$target
        AppliedSequence=$motion[0].sequence
        CommitSequence=$motion[0].commitRef
        CollectedSequence=$motion[0].collectedRef
    }
}

function ConvertFrom-LiveTrace {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary] $Launcher,
        [Parameter(Mandatory)][System.Collections.IDictionary] $Receipt,
        [Parameter(Mandatory)][System.Collections.IDictionary] $Plan,
        [Parameter(Mandatory)][System.Collections.IDictionary] $Expected,
        [Parameter(Mandatory)][string] $LogDirectory,
        [System.Collections.IDictionary] $InterruptionReceipt,
        [System.Collections.IDictionary] $PeerExpiryReceipt,
        [System.Collections.IDictionary] $FullDisplayReview
    )
    if ($Launcher.schemaVersion -ne 1 -or $Launcher.scope -cne 'windows-live' -or
        $Launcher.subject -cne 'experiences/movement/multiplayer' -or $Receipt.subject -cne $Launcher.subject -or
        $Receipt.run -cne $Launcher.runId -or $Receipt.evidenceLayer -cne 'launcher-collection' -or
        $Receipt.launcher -cne 'launcher.json' -or $Receipt.result -cne 'pass' -or
        $null -eq $Receipt.exitCode -or $Receipt.exitCode -ne 0 -or $Plan.AnchorTick -ne $Launcher.anchorTick) {
        throw 'Missing matching completed launcher collection or scenario anchor'
    }
    Assert-ObservationId $Launcher.runId 'launcher run'
    Assert-ObservationNumber $Launcher.sessionId 'launcher session' 1
    Assert-ObservationNumber $Launcher.anchorTick 'scenario anchor' 1
    $openedDisplay = $null
    if ($Plan.Contains('D29Exercise') -and ($Plan.D29Exercise -isnot [string] -or $Plan.D29Exercise -cne 'FullDisplay')) {
        throw 'Separate addon denial evidence is outside the ordinary Full trace'
    }
    if ($FullDisplayReview -or $Plan.Contains('FullDisplay') -or $Plan.Contains('D29Exercise')) {
        . "$PSScriptRoot/scenarios/full-display.ps1"
        . "$PSScriptRoot/session/viewer-display.ps1"
        . "$PSScriptRoot/session/full-viewer-display.ps1"
        . "$PSScriptRoot/session/full-display-binding.ps1"
        . "$PSScriptRoot/session/full-display-review.ps1"
        $openedDisplay = Open-LiveFullDisplayReview $Launcher $Receipt $Plan $FullDisplayReview
    }
    $displayRecipients = @{}
    $displayWorkers = [Collections.Generic.List[object]]::new()
    $roleByRecipient = @{ 'A:1'='A'; 'B:1'='B'; 'B:2'='BClean'; 'B:3'='BCrash' }
    $attemptByRole = @{ Host=1; A=1; B=1; BClean=2; BCrash=3 }
    $records = @{}
    $processBirths = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($record in $Launcher.processes) {
        if ($record.role -ceq 'Blank') { continue }
        if ($record.role -cnotin $attemptByRole.Keys -or $records.ContainsKey($record.role) -or
            $record.attempt -ne $attemptByRole[$record.role] -or $null -eq $record.exit) {
            throw 'Invalid or duplicate launcher role attempt'
        }
        $isCrash = $record.role -ceq 'BClean'
        if (($isCrash -and $record.stop -cne 'Crash') -or
            (!$isCrash -and ($record.stop -cne 'Clean' -or $record.exit -ne 0))) {
            throw 'Incomplete launcher role stop evidence'
        }
        Assert-ObservationNumber $record.identity 'launcher process identity' 1
        Assert-ObservationNumber $record.pid 'launcher process PID' 1
        $started = [DateTimeOffset]::MinValue
        if (![DateTimeOffset]::TryParse([string]$record.startedAt, [ref]$started) -or
            !$processBirths.Add("$($record.pid)/$($started.UtcDateTime.Ticks)")) {
            throw 'Missing or duplicate launcher process birth identity'
        }
        $records[$record.role] = $record
    }
    if ($records.Count -ne $attemptByRole.Count) { throw 'Missing launcher role attempts' }
    $manifest = [ordered]@{
        schemaVersion=1; scope=$Launcher.scope; runId=$Launcher.runId; sessionId=[string]$Launcher.sessionId
        bodyId=$null; processes=@{ authority=[string]$records.Host.identity }; workers=@{}
    }
    $hostLog = @(Read-ObservationJson @(Read-ObservationLog $LogDirectory "$($records.Host.trace).authority.jsonl"))
    if ($hostLog.Count -lt 3 -or $hostLog[0].kind -cne 'authorityCapture' -or $hostLog[0].schemaVersion -ne 1 -or
        $hostLog[0].runId -ne $Launcher.sessionId -or $hostLog[0].sessionId -ne $Launcher.sessionId -or
        $hostLog[0].process -ne $records.Host.identity) { throw 'Authority trace identity mismatch' }
    $footer = $hostLog[-1]
    if ($footer.kind -cne 'end' -or $footer.complete -isnot [bool] -or !$footer.complete -or
        $footer.stopComplete -isnot [bool] -or !$footer.stopComplete -or
        $footer.incompleteTicks -ne 0 -or $footer.workerTelemetryDrops -ne 0) { throw 'Missing complete authority footer' }
    $hostRows = @($hostLog[1..($hostLog.Count-2)])
    Assert-ObservationSequence $hostRows $footer.attempted $footer.written $footer.droppedRecords
    $hostTiming = @(Read-ObservationLog $LogDirectory $records.Host.trace)
    $timingHeader = @(Read-ObservationJson @($hostTiming[0]))
    if ($timingHeader[0].kind -cne 'capture' -or $timingHeader[0].role -cne 'authority' -or
        $timingHeader[0].schemaVersion -ne 1 -or $timingHeader[0].process -ne $records.Host.identity -or
        $timingHeader[0].runId -ne $Launcher.sessionId -or $timingHeader[0].sessionId -ne $Launcher.sessionId) {
        throw 'Authority checkpoint trace identity mismatch'
    }
    $commits = @{}
    $admissions = @{}
    $retirements = @{}
    $publications = @{}
    $hostWorker = @{}
    $workerReady = @{}
    $workerLost = @{}
    $workerShutdown = @{}
    $qualifications = [Collections.Generic.List[object]]::new()
    $hostInputCollected = [Collections.Generic.List[object]]::new()
    $committedDirections = [Collections.Generic.List[object]]::new()
    $validatedWorkerReplies = [ordered]@{}
    $validatedContactIds = [Collections.Generic.HashSet[long]]::new()
    $workerReplyValues = [Collections.Generic.List[object]]::new()
    $lane = @{}
    $hostStop = $null
    $hostCues = [Collections.Generic.List[object]]::new()
    $appliedOrdinals = [Collections.Generic.HashSet[long]]::new()
    $appliedLaneInputs = [Collections.Generic.List[object]]::new()
    $lastCommit = 0
    foreach ($row in $hostRows) {
        switch -CaseSensitive ($row.kind) {
            laneCommit {
                Assert-ObservationNumber $row.tick 'committed tick' 1
                if ($row.tick -ne $lastCommit + 1 -or $row.snapshotStatus -cne 'observed' -or !$row.snapshot) {
                    throw 'Missing consecutive authority commit or canonical snapshot'
                }
                if ($row.Contains('committedDirection')) {
                    if (!$row.Contains('requestId')) { throw 'Committed direction lacks the request field' }
                    $direction = $row.committedDirection
                    if ($null -eq $row.requestId) {
                        if ($null -ne $direction) { throw 'Committed direction without a lane request' }
                    } else {
                        Assert-ObservationNumber $row.requestId 'committed direction request' 1
                        if (($direction -isnot [int] -and $direction -isnot [long]) -or $direction -notin -1,0,1) {
                            throw 'Invalid committed lane direction'
                        }
                    }
                    $committedDirections.Add([ordered]@{
                        process=$manifest.processes.authority; sourceSequence=$row.sequence; tick=$row.tick
                        requestId=$row.requestId; committedDirection=$direction
                    })
                }
                $commits[[string]$row.tick] = $row.snapshot
                $lane[[string]$row.tick] = $row
                $lastCommit = $row.tick
            }
            host_input_collected {
                foreach ($field in 'peer','collectedTick') {
                    Assert-ObservationNumber $row[$field] "host collected input $field" 1
                }
                foreach ($field in 'epoch','inputSequence','targetTick') {
                    Assert-ObservationNumber $row[$field] "host collected input $field"
                }
                $hostInputCollected.Add([ordered]@{
                    process=$manifest.processes.authority; sourceSequence=$row.sequence; peer=$row.peer; epoch=$row.epoch
                    inputSequence=$row.inputSequence; targetTick=$row.targetTick; collectedTick=$row.collectedTick
                })
            }
            admittedPeer {
                foreach ($f in 'peer','epoch','player') { Assert-ObservationNumber $row[$f] "admitted $f" 1 }
                $epoch = [string]$row.epoch
                if (!$admissions.ContainsKey($epoch)) { $admissions[$epoch] = [Collections.Generic.List[object]]::new() }
                if ($openedDisplay -and $null -eq $row.tick) {
                    $matches = @($hostRows | Where-Object {
                        $_.kind -ceq 'admittedPeer' -and $_.peer -eq $row.peer -and $_.epoch -eq $row.epoch -and $_.player -eq $row.player
                    })
                    if ($matches.Count -ne 2 -or $matches[0].sequence -ne $row.sequence -or $null -eq $matches[1].tick) {
                        throw 'Unmatched or repeated native admission declaration'
                    }
                    Assert-ObservationNumber $matches[1].tick 'native admission activation tick' 1
                } else {
                    $admissions[$epoch].Add($row)
                }
            }
            retiredPeer {
                foreach ($field in 'peer','epoch','player','tick') {
                    Assert-ObservationNumber $row[$field] "retired peer $field" 1
                }
                Assert-ObservationNumber $row.timeoutSeconds 'retired peer timeout'
                if ($null -ne $row.idleMilliseconds) {
                    Assert-ObservationNumber $row.idleMilliseconds 'retired peer idle'
                }
                $epoch = [string]$row.epoch
                $admitted = $admissions[$epoch]
                if ($row.reason -cnotin 'clean','timeout','replacement','unknown' -or $retirements.ContainsKey($epoch) -or
                    !$admitted -or $admitted.Count -ne 1 -or $admitted[0].peer -ne $row.peer -or
                    $admitted[0].player -ne $row.player -or
                    ($null -ne $admitted[0].tick -and $row.tick -lt $admitted[0].tick)) {
                    throw 'Invalid, repeated or out-of-order native retirement'
                }
                $retirements[$epoch] = $row
            }
            committedCue {
                Assert-ObservationNumber $row.tick 'committed cue tick' 1
                Assert-ObservationNumber $row.id 'committed cue ID' 1
                $hostCues.Add($row)
            }
            publishState {
                foreach ($f in 'peer','epoch','tick') { Assert-ObservationNumber $row[$f] "publication $f" 1 }
                $key = "$($row.peer)/$($row.epoch)/$($row.tick)"
                if ($publications.ContainsKey($key)) { throw 'Duplicate state publication' }
                $publications[$key] = $row.state
            }
            publishCue { }
            worker {
                foreach ($f in 'tick','requestTick','requestId','incarnation') { Assert-ObservationNumber $row[$f] "host worker $f" 1 }
                $key = "$($row.incarnation)/$($row.requestId)"
                if ($hostWorker.ContainsKey($key)) { throw 'Duplicate host worker link' }
                $hostWorker[$key] = $row
            }
            validatedWorkerReply {
                $observed = Read-ObservedValidatedWorkerReply $row $manifest.processes.authority
                $key = "$($observed.incarnation)/$($observed.requestId)"
                if ($validatedWorkerReplies.Contains($key) -or
                    ($observed.contact -and !$validatedContactIds.Add($observed.contact.cueId))) {
                    throw 'Duplicate validated worker reply or contact observation'
                }
                $validatedWorkerReplies[$key] = $observed
            }
            workerQualification { $qualifications.Add($row) }
            { $_ -cin 'workerReady','workerLost','workerShutdown' } {
                Assert-ObservationNumber $row.incarnation 'worker lifecycle incarnation' 1
                if ($row.kind -cne 'workerLost' -or $null -ne $row.workerPid) {
                    Assert-ObservationNumber $row.workerPid 'worker lifecycle PID' 1
                }
                $events = switch -CaseSensitive ($row.kind) {
                    workerReady { $workerReady }; workerLost { $workerLost }; workerShutdown { $workerShutdown }
                }
                $key = [string]$row.incarnation
                if ($events.ContainsKey($key)) { throw 'Duplicate worker lifecycle observation' }
                $events[$key] = $row
            }
            workerDisabled { throw 'Authority observed worker supervisor disabled' }
            hostStop {
                if ($hostStop) { throw 'Duplicate authority stop observation' }
                $hostStop = $row
            }
            appliedLaneInput {
                Assert-LiveAppliedLaneInput $row $hostRows $admissions $lane $appliedOrdinals
                $appliedLaneInputs.Add($row)
            }
            { $_ -cin 'viewerDisplaySettings','viewerDisplayScheduled','viewerDisplay' } {
                if (!$openedDisplay) { throw 'Viewer display row outside independently reviewed Full' }
                Assert-LiveFullDisplayRow $row $openedDisplay
            }
            default { throw 'Unknown authority observation kind' }
        }
    }
    foreach ($key in $validatedWorkerReplies.Keys) {
        $observed = $validatedWorkerReplies[$key]
        $exchange = $hostWorker[$key]
        if ($exchange -and $exchange.outcome -ceq 'reply') {
            foreach ($field in 'returnedRequestId','returnedIncarnation') {
                Assert-ObservationNumber $exchange[$field] "host transport reply $field" 1
            }
        }
        if (!$exchange -or $exchange.outcome -cne 'reply' -or $exchange.tick -ne $observed.tick -or
            $exchange.returnedRequestId -ne $observed.requestId -or $exchange.returnedIncarnation -ne $observed.incarnation) {
            throw 'Validated worker reply lacks its matching host transport reply'
        }
    }
    if ($lastCommit -ne $footer.lastTick) { throw 'Authority final committed tick mismatch' }
    if ($hostRows[-1].kind -cne 'hostStop' -or $hostStop.tick -ne $lastCommit -or
        $null -eq $hostStop.debt -or $hostStop.debt -ne 0 -or
        $null -eq $hostStop.appExitCode -or $hostStop.appExitCode -ne 0) {
        throw 'Missing complete authority stop observation'
    }
    foreach ($field in 'sessionClosed','endpointStopped','workerAtAppExit','workerShutdown') {
        if ($hostStop[$field] -isnot [bool] -or !$hostStop[$field]) { throw 'Incomplete authority stop state' }
    }

    $actors = @{}
    $actorPlayers = @{}
    $clients = @{}
    foreach ($role in 'A','B','BClean','BCrash') {
        $record = $records[$role]
        $header = @(Read-LiveClientCheckpointHeader $LogDirectory $record)
        $identity = @(Read-ObservationJson $header)
        if ($identity.Count -ne 1 -or $identity[0].kind -cne 'capture' -or $identity[0].schemaVersion -ne 1 -or
            $identity[0].role -cne 'client' -or $identity[0].runId -ne $Launcher.sessionId -or
            $identity[0].sessionId -ne $Launcher.sessionId -or $identity[0].process -ne $record.identity) {
            throw 'Client capture identity mismatch'
        }
        $data = Read-ObservationClient @(Read-ObservationLog $LogDirectory $record.log)
        $rawEpoch = [string]$data.baseline.epoch
        $binding = @($admissions[$rawEpoch] | Where-Object { !$record.peer -or $_.peer -eq $record.peer })
        if ($binding.Count -ne 1) { throw 'Missing or ambiguous observed client admission' }
        $data.binding = $binding[0]
        $actor = if ($role -ceq 'A') { 'A' } else { 'B' }
        $player = [string]$data.binding.player
        if (($actors.ContainsKey($player) -and $actors[$player] -cne $actor) -or
            ($actorPlayers.ContainsKey($actor) -and $actorPlayers[$actor] -cne $player)) {
            throw 'Inconsistent stable actor binding'
        }
        $actors[$player] = $actor
        $actorPlayers[$actor] = $player
        if (@($clients.Values | Where-Object { $_.binding.epoch -eq $data.binding.epoch -and
            $_.binding.player -eq $data.binding.player }).Count) { throw 'Reused client admission epoch' }
        $manifest.processes[$role] = [string]$record.identity
        $data.projected = [Collections.Generic.List[object]]::new()
        $clients[$role] = $data
        if ($openedDisplay -and $role -cin 'A','B') {
            $timingRows = @(Read-ObservationJson @(Read-ObservationLog $LogDirectory $record.trace))
            $displayRecipients[$role] = New-LiveFullDisplayRecipient $identity[0] $timingRows $data $record $Launcher
        }
    }

    $phases = @{}
    foreach ($phase in $Launcher.phases) {
        if ($phases.ContainsKey($phase.signal)) { throw 'Duplicate launcher checkpoint' }
        $phases[$phase.signal] = $phase
    }
    $canonicalExpiry = 'b-crash-away'
    $canonicalSamples = @($Expected.Samples | Where-Object Id -CEQ $canonicalExpiry)
    if ($Launcher.mode -or $Receipt.mode -or $canonicalSamples.Count -or
        $canonicalExpiry -cin $Plan.Signals.Keys -or $phases.ContainsKey($canonicalExpiry)) {
        $expirySignal = $Plan.Signals[$canonicalExpiry]
        $selector = $expirySignal.RequiresPeerExpiry
        $expiryKinds = @($Plan.Signals.Keys | Where-Object {
            $Plan.Signals[$_].Kind -ceq 'ConfirmedTickAfterPeerExpiry'
        })
        if (($Launcher.mode -and $Launcher.mode -cne 'Full') -or ($Receipt.mode -and $Receipt.mode -cne 'Full') -or
            $canonicalSamples.Count -ne 1 -or !$phases.ContainsKey($canonicalExpiry) -or
            $expiryKinds.Count -ne 1 -or $expiryKinds[0] -cne $canonicalExpiry -or
            $expirySignal.SourceRole -cne 'Host' -or $expirySignal.Tick -ne $Launcher.anchorTick + 3474 -or
            $selector.Player -cne 'B' -or $selector.Attempt -ne 2 -or $selector.ProcessRole -cne 'BClean' -or
            $selector.TimeoutSeconds -ne 10 -or $selector.BeforeTick -ne $Launcher.anchorTick + 3440) {
            throw 'Missing, duplicate or mislabeled canonical Full crash-away expiry checkpoint'
        }
        Assert-ObservationNumber $expirySignal.Tick 'canonical crash-away tick' 1
        Assert-ObservationNumber $selector.BeforeTick 'canonical Full expiry cutoff' 1
    }
    $authority = [Collections.Generic.List[object]]::new()
    $lastTick = 0
    $cueTick = 0
    $checkpointTicks = @{}
    $lastCleanTick = 0
    foreach ($sample in $Expected.Samples) {
        $signal = $Plan.Signals[$sample.Id]
        $phase = $phases[$sample.Id]
        if (!$signal -or !$phase -or $phase.role -cne $signal.SourceRole -or !$records.ContainsKey($phase.role) -or
            $phase.process -ne $records[$phase.role].identity -or $phase.attempt -ne $records[$phase.role].attempt) {
            throw 'Missing or mismatched observed scenario checkpoint'
        }
        Assert-ObservationNumber $phase.tick 'checkpoint tick' 1
        Assert-ObservationNumber $phase.line 'checkpoint source line' 1
        $tick = $phase.tick
        if ($tick -le $lastTick -or !$commits.ContainsKey([string]$tick)) { throw 'Missing exact committed checkpoint' }
        if ($phase.role -cne 'Host' -and $phase.log -cne $records[$phase.role].log) {
            throw 'Checkpoint cites the wrong producer log'
        }
        if ($signal.Kind -ceq 'FirstBaseline') {
            if ($phase.role -ceq 'Host' -or $phase.attempt -ne $signal.Attempt -or $tick -gt $signal.ByTick -or
                $clients[$phase.role].baseline.tick -ne $tick -or $phase.line -ne $clients[$phase.role].baseline.line) {
                throw 'Checkpoint does not select the observed first baseline'
            }
        } elseif ($signal.Kind -cnotin 'ConfirmedTick','ConfirmedTickAfterPeerExpiry' -or $tick -ne $signal.Tick) {
            throw 'Checkpoint differs from the planned exact tick'
        }
        if ($phase.role -ceq 'Host') {
            Assert-LiveHostCheckpointSource $phase $records.Host $hostLog $hostTiming $lane[[string]$tick]
        } else {
            $chosen = $clients[$phase.role].snapshots[[string]$tick]
            if (!$chosen -or $phase.line -ne $chosen.line -or $phase.epoch -ne $chosen.epoch) {
                throw 'Checkpoint does not match the client source line'
            }
        }

        if ($signal.Kind -ceq 'ConfirmedTickAfterPeerExpiry') {
            $expiry = $signal.RequiresPeerExpiry
            $old = $clients.BClean.binding
            if (!$PeerExpiryReceipt -or $phase.role -cne 'Host' -or $expiry.Player -cne 'B' -or
                $expiry.Attempt -ne 2 -or $expiry.ProcessRole -cne 'BClean' -or !$lastCleanTick -or
                $PeerExpiryReceipt.schemaVersion -ne 1 -or $PeerExpiryReceipt.kind -cne 'peer-expired' -or
                $PeerExpiryReceipt.reason -cne 'timeout' -or $PeerExpiryReceipt.runId -cne $Launcher.runId -or
                $PeerExpiryReceipt.sessionId -ne $Launcher.sessionId -or $PeerExpiryReceipt.authorityProcess -ne $records.Host.identity -or
                $PeerExpiryReceipt.clientProcess -ne $records.BClean.identity -or
                $PeerExpiryReceipt.peer -ne $old.peer -or $PeerExpiryReceipt.epoch -ne $old.epoch -or
                $PeerExpiryReceipt.timeoutSeconds -ne $expiry.TimeoutSeconds -or
                $PeerExpiryReceipt.tick -le $lastCleanTick -or $PeerExpiryReceipt.tick -ge $expiry.BeforeTick -or
                $expiry.BeforeTick -ge $tick -or !$commits.ContainsKey([string]$PeerExpiryReceipt.tick)) {
                throw 'Missing observed old-peer expiry before crash-away'
            }
            Assert-ObservationId $PeerExpiryReceipt.evidenceId 'peer expiry evidence'
            $record = $records.BClean
            $crashTick = $record.crashObservedTick
            Assert-ObservationNumber $crashTick 'observed B:2 crash tick' 1
            $retired = $retirements[[string]$old.epoch]
            $next = $clients.BCrash.binding
            $firstA = $clients.A.binding
            $firstB = $clients.B.binding
            $firstRetirement = $retirements[[string]$firstB.epoch]
            if ($firstA.sequence -ge $firstB.sequence -or $firstB.sequence -ge $old.sequence -or
                $firstB.player -ne $old.player -or $firstB.peer -eq $old.peer -or
                ($null -ne $firstA.tick -and $null -ne $firstB.tick -and $firstA.tick -gt $firstB.tick) -or
                ($null -ne $firstB.tick -and $null -ne $old.tick -and $firstB.tick -gt $old.tick) -or
                ($null -ne $records.A.admissionSequence -and $records.A.admissionSequence -ne $firstA.sequence) -or
                ($null -ne $records.B.admissionSequence -and $records.B.admissionSequence -ne $firstB.sequence) -or
                ($null -ne $record.admissionSequence -and $record.admissionSequence -ne $old.sequence) -or
                ($firstRetirement -and ($firstRetirement.sequence -ge $old.sequence -or
                    ($null -ne $old.tick -and $firstRetirement.tick -gt $old.tick)))) {
                throw 'Unexpected native admission or prior retirement order before B:2 timeout'
            }
            if (!$retired -or $record.stopDiagnostics.verdict -cne 'crash-exit' -or $crashTick -lt $lastCleanTick -or
                $expiry.TimeoutSeconds -ne 10 -or $retired.reason -cne 'timeout' -or $retired.timeoutSeconds -ne $expiry.TimeoutSeconds -or
                $null -eq $retired.idleMilliseconds -or $retired.idleMilliseconds -lt 1000 * $expiry.TimeoutSeconds -or
                $retired.tick -le $crashTick -or $retired.tick -ne $PeerExpiryReceipt.tick -or
                $retired.sequence -ge $next.sequence -or $next.peer -eq $old.peer -or $next.player -ne $old.player -or
                $retired.tick -ge $clients.BCrash.baseline.tick -or
                ($null -ne $next.tick -and ($next.tick -lt $retired.tick -or $next.tick -gt $clients.BCrash.baseline.tick))) {
                throw 'Missing or mismatched authoritative B:2 timeout retirement and fresh activation'
            }
            $observed = $phase.peerRetirement
            if ($observed -isnot [System.Collections.IDictionary] -or $observed.role -cne 'BClean' -or
                $observed.attempt -ne 2 -or $observed.process -ne $record.identity -or
                $observed.crashObservedTick -ne $crashTick -or $observed.admissionSequence -ne $old.sequence -or
                $observed.firstAdmissionSequence -ne $firstB.sequence -or $observed.firstEpoch -ne $firstB.epoch -or
                $observed.beforeTick -ne $expiry.BeforeTick) {
                throw 'Crash-away phase lacks the matched retirement observation'
            }
            foreach ($field in 'peer','player','epoch','sequence','tick','timeoutSeconds','idleMilliseconds','reason') {
                if ($observed[$field] -cne $retired[$field]) { throw "Crash-away phase disagrees with native retirement $field" }
            }
            for ($priorTick = $lastCleanTick + 1; $priorTick -lt $expiry.BeforeTick; $priorTick++) {
                $step = $lane[[string]$priorTick]
                if ($step.snapshot.owner -eq $actorPlayers.A -and $step.beforeXMm -ne $step.afterXMm) {
                    throw 'Unexpected A movement before the post-expiry input target'
                }
            }
        }
        $checkpointTicks[$sample.Id] = $tick
        $state = $commits[[string]$tick]
        Assert-ObservationNumber $state.bodyId 'authority body' 1
        if (!$manifest.bodyId) { $manifest.bodyId = [string]$state.bodyId }
        $authority.Add(@{
            sample=$sample.Id; tick=$tick; bodyId=[string]$state.bodyId
            positionMm=$state.positionMm; revision=$state.revision; contacts=$state.contacts
            owner=(Get-ObservationOwner $state.owner $actors)
            cueIds=@($hostCues | Where-Object {$_.tick -gt $cueTick -and $_.tick -le $tick} | ForEach-Object {[string]$_.id})
        })
        $cueTick = $tick
        $lastTick = $tick
        foreach ($wanted in $sample.To) {
            $role = $roleByRecipient[$wanted]
            if (!$role) { throw 'Unrecognized frozen recipient' }
            if ($role -ceq 'BClean') { $lastCleanTick = $tick }
            $client = $clients[$role]
            $observed = $client.snapshots[[string]$tick]
            $publication = "$($client.binding.peer)/$($client.binding.epoch)/$tick"
            if (!$observed -or !$publications.ContainsKey($publication)) { throw 'Missing exact client checkpoint or host publication' }
            $deliveries = [Collections.Generic.List[string]]::new()
            while ($client.cueOffset -lt $client.cues.Count -and $client.cues[$client.cueOffset].deliveredThrough -le $tick) {
                $deliveries.Add($client.cues[$client.cueOffset].id)
                $client.cueOffset++
            }
            $actor,$epoch = $wanted.Split(':')
            $client.projected.Add(@{
                sample=$sample.Id; tick=$observed.tick; bodyId=$observed.bodyId
                recipient=$actor; epoch=[int]$epoch; process=$manifest.processes[$role]
                positionMm=$observed.positionMm; owner=(Get-ObservationOwner $observed.owner $actors)
                contacts=$observed.contacts; revision=$observed.revision; cueIds=$deliveries.ToArray()
            })
        }
    }
    $clientTraces = foreach ($role in 'A','B','BClean','BCrash') {
        $client = $clients[$role]
        if ($client.cueOffset -lt $client.cues.Count -and $client.cues[$client.cueOffset].deliveredThrough -le $lastTick) {
            throw 'Unassigned client cue inside the selected run'
        }
        @{schemaVersion=1;runId=$manifest.runId;sessionId=$manifest.sessionId;process=$manifest.processes[$role]
          droppedRecords=0;role=$role;rows=$client.projected.ToArray()}
    }

    $links = [Collections.Generic.List[object]]::new()
    $controlEvidence = @()
    if (@($Plan.Steps | Where-Object Action -CEQ 'Control').Count -or @($Launcher.controls | Where-Object scope).Count) {
        $stderr = @()
        if (@($Plan.Steps | Where-Object Control -CIn @('expired-generation','bad-second-command','bad-worker-reply')).Count) {
            $hostLogStem = [IO.Path]::GetFileNameWithoutExtension($records.Host.log)
            if ($records.Host.stderr -cne "$hostLogStem.stderr.log") { throw 'Missing owned host validator stderr capture' }
            $stderr = @(Read-ObservationLog $LogDirectory $records.Host.stderr)
        }
        $controlEvidence = @(Join-LiveNativeControlObservation $Launcher $Plan $records.Host $Expected $checkpointTicks $lane $clients `
            $roleByRecipient $publications $hostCues $hostWorker $stderr)
    }
    $joinedTicks = @{}
    $prefix = [Collections.Generic.List[object]]::new()
    $prefixWithoutLaneMotion = [Collections.Generic.List[object]]::new()
    $interrupted = $null
    $fresh = $null
    if ($checkpointTicks.ContainsKey('worker-interrupted') -or $InterruptionReceipt -or $Launcher.workerInterruption) {
        $observed = $Launcher.workerInterruption
        if (!$observed -or !$checkpointTicks.ContainsKey('fresh-worker-control') -or
            !$checkpointTicks.ContainsKey('worker-interrupted') -or $observed.hostProcess -ne $records.Host.identity -or
            $observed.authorityLog -cne "$($records.Host.trace).authority.jsonl") {
            throw 'Missing matching launcher worker interruption receipt'
        }
        if (!$controlEvidence.Count) { Assert-ObservationId $observed.evidenceId 'interruption evidence' }
        foreach ($field in 'controlTick','process','pid','requestId','requestTick','incarnation','qualificationSequence',
            'exchangeSequence','lostSequence','replacementSequence','replacementIncarnation','replacementProcess',
            'replacementShutdownSequence','recoveredExchangeSequence') {
            Assert-ObservationNumber $observed[$field] "launcher interruption $field" 1
        }
        if ($qualifications.Count -ne 1) { throw 'Missing or unrelated worker qualification observation' }
        $qualification = $qualifications[0]
        foreach ($field in 'tick','requestId','workerPid','requestedIncarnation','incarnation') {
            Assert-ObservationNumber $qualification[$field] "worker qualification $field" 1
        }
        if ($qualification.sequence -ne $observed.qualificationSequence -or $qualification.outcome -cne 'exited' -or
            $null -ne $qualification.refusal -or $null -ne $qualification.failure -or $null -ne $qualification.osErrorKind -or
            $qualification.workerPid -ne $observed.pid -or $qualification.incarnation -ne $observed.incarnation -or
            $qualification.requestedIncarnation -ne $qualification.incarnation -or
            $qualification.tick -ne $observed.requestTick -or $qualification.requestId -ne $observed.requestId -or
            $qualification.tick -lt $observed.controlTick) {
            throw 'Worker qualification does not confirm the selected owned exchange exit'
        }
        $controls = @($Launcher.controls | Where-Object {
            $_.name -ceq 'worker-interrupted' -and $_.evidenceId -ceq $observed.evidenceId -and $_.tick -eq $observed.controlTick
        })
        if ($controlEvidence.Count) {
            $recoveryControl = @($Launcher.controls | Where-Object name -CEQ 'fresh-worker-control')
            if ($controls.Count -ne 1 -or $controls[0].workerIncarnation -ne $qualification.incarnation -or
                $recoveryControl.Count -ne 1 -or $recoveryControl[0].workerIncarnation -ne $observed.replacementIncarnation) {
                throw 'Worker qualification differs from the bound native control receipts'
            }
        }
        $oldProcess = @($Launcher.workers | Where-Object identity -EQ $observed.process)
        $newProcess = @($Launcher.workers | Where-Object identity -EQ $observed.replacementProcess)
        if ($oldProcess.Count -ne 1 -or $oldProcess[0].pid -ne $qualification.workerPid -or
            $oldProcess[0].hostPid -ne $records.Host.pid -or $oldProcess[0].stop -cne 'deliberate-interruption' -or
            ($oldProcess[0].exit -isnot [int] -and $oldProcess[0].exit -isnot [long]) -or !$oldProcess[0].exit -or
            ($null -ne $qualification.exitCode -and $qualification.exitCode -ne $oldProcess[0].exit)) {
            throw 'Interrupted worker lacks matching actual child exit'
        }
        $incarnation = [string]$qualification.incarnation
        $loss = $workerLost[$incarnation]
        $ready = $workerReady[$incarnation]
        $newIncarnation = [string]$observed.replacementIncarnation
        $newReady = $workerReady[$newIncarnation]
        $newStop = $workerShutdown[$newIncarnation]
        if (!$ready -or $ready.workerPid -ne $qualification.workerPid -or $ready.sequence -ge $qualification.sequence -or
            !$loss -or $ready.sequence -ge $loss.sequence -or $loss.sequence -ne $observed.lostSequence -or
            $loss.workerPid -ne $qualification.workerPid -or $loss.failure.kind -cne 'exited' -or
            ($null -ne $loss.failure.exitCode -and $loss.failure.exitCode -ne $oldProcess[0].exit) -or
            $observed.replacementIncarnation -le $qualification.incarnation -or $newProcess.Count -ne 1 -or
            $newProcess[0].pid -eq $qualification.workerPid -or $newProcess[0].hostPid -ne $records.Host.pid -or
            !$newReady -or $newReady.sequence -le $loss.sequence -or $newReady.sequence -ne $observed.replacementSequence -or
            $newReady.workerPid -ne $newProcess[0].pid -or !$newStop -or $newStop.sequence -ne $observed.replacementShutdownSequence -or
            $newStop.workerPid -ne $newProcess[0].pid -or $newStop.sequence -le $observed.recoveredExchangeSequence -or
            $newReady.sequence -ge $observed.recoveredExchangeSequence) {
            throw 'Worker interruption loss or replacement lifecycle differs from sidecar'
        }
        $event = $hostWorker["$incarnation/$($qualification.requestId)"]
        $atInterruption = if ($event) { $lane[[string]$event.tick] }
        $nonReply = $event -and ($event.outcome -cin 'expired','unavailable' -or
            ($event.outcome -ceq 'fault' -and $event.failure.kind -ceq 'exited' -and
             ($null -eq $event.failure.exitCode -or $event.failure.exitCode -eq $oldProcess[0].exit)))
        if ($controls.Count -ne 1 -or !$nonReply -or $event.workerPid -ne $qualification.workerPid -or
            $event.sequence -ne $observed.exchangeSequence -or $event.sequence -le $ready.sequence -or
            $event.requestTick -ne $qualification.tick -or $event.tick -ne $qualification.tick -or
            $null -ne $event.returnedRequestId -or $null -ne $event.returnedIncarnation -or
            $event.tick -gt $checkpointTicks['worker-interrupted'] -or !$atInterruption -or
            $null -eq $atInterruption.beforeXMm -or $null -eq $atInterruption.afterXMm -or
            $atInterruption.beforeXMm -ne $atInterruption.afterXMm) {
            throw 'Unproven worker interruption or committed effect at interrupted tick'
        }
        $proof = @{
            schemaVersion=1;kind='worker-interrupted';runId=$Launcher.runId;sessionId=$Launcher.sessionId
            authorityProcess=$records.Host.identity;workerPid=$qualification.workerPid;incarnation=$qualification.incarnation
            requestId=$qualification.requestId;tick=$observed.controlTick;exitCode=$oldProcess[0].exit;evidenceId=$observed.evidenceId
        }
        if ($InterruptionReceipt) {
            foreach ($field in $proof.Keys) {
                if ($InterruptionReceipt[$field] -cne $proof[$field]) { throw 'Independent interruption receipt differs from observed sources' }
            }
        }
        $interrupted = @{ proof=$proof; loss=$loss; event=$event; qualification=$qualification; launcher=$observed }
    } elseif ($qualifications.Count) {
        throw 'Unrelated worker qualification observation'
    }
    $workers = @{}
    foreach ($record in $Launcher.workers) {
        Assert-ObservationNumber $record.pid 'worker PID' 1
        Assert-ObservationNumber $record.identity 'worker process identity' 1
        $started = [DateTimeOffset]::MinValue
        if (![DateTimeOffset]::TryParse([string]$record.startedAt, [ref]$started) -or
            !$processBirths.Add("$($record.pid)/$($started.UtcDateTime.Ticks)")) {
            throw 'Missing or duplicate worker process birth identity'
        }
        if ($record.role -cne 'Worker' -or $record.hostPid -ne $records.Host.pid -or $record.log -cne 'worker.log' -or
            !$record.startedAt -or $null -eq $record.exit -or $workers.ContainsKey([string]$record.pid)) {
            throw 'Missing independently identified worker process exit'
        }
        $workers[[string]$record.pid] = $record
    }
    $workerNames = @(Get-ChildItem -LiteralPath $LogDirectory -Filter 'worker.log*' -File -ErrorAction Stop |
        Where-Object { $_.Name -cmatch '\Aworker\.log(?:\.incarnation-[1-9][0-9]*)?\z' } | Select-Object -ExpandProperty Name)
    if (!$workers.Count -or $workerNames.Count -ne $workers.Count -or 'worker.log' -cnotin $workerNames) {
        throw 'Missing or extra independently observed worker logs'
    }
    $workerTraces = foreach ($name in $workerNames) {
        $recordsForWorker = @(Read-ObservationJson @(Read-ObservationLog $LogDirectory $name))
        $end = $recordsForWorker[-1]
        $hasFooter = $end.kind -ceq 'worker_footer'
        Assert-ObservationNumber $end.incarnation 'worker incarnation' 1
        Assert-ObservationNumber $end.pid 'worker PID' 1
        $incarnation = $end.incarnation
        $pidKey = [string]$end.pid
        $ready = $workerReady[[string]$incarnation]
        if (!$workers.ContainsKey($pidKey) -or $manifest.workers.ContainsKey([string]$incarnation) -or
            ($name -cne 'worker.log' -and $name -cne "worker.log.incarnation-$incarnation") -or
            $end.schemaVersion -ne 1 -or !$ready -or $ready.workerPid -ne $end.pid) {
            throw 'Missing complete worker footer or worker identity mismatch'
        }
        $record = $workers[$pidKey]
        [void]$workers.Remove($pidKey)
        $isInterrupted = $interrupted -and $incarnation -eq $interrupted.proof.incarnation
        if ($isInterrupted) {
            if ($hasFooter -or $record.pid -ne $interrupted.proof.workerPid -or $record.exit -ne $interrupted.proof.exitCode -or
                $ready.sequence -ge $interrupted.loss.sequence -or $workerShutdown.ContainsKey([string]$incarnation)) {
                throw 'Interrupted worker lacks matching actual child exit or has conflicting terminal evidence'
            }
            $rows = $recordsForWorker
        } else {
            $shutdown = $workerShutdown[[string]$incarnation]
            if (!$hasFooter -or $end.complete -isnot [bool] -or !$end.complete -or $record.exit -ne 0 -or
                !$shutdown -or $shutdown.workerPid -ne $record.pid -or $shutdown.clean -isnot [bool] -or !$shutdown.clean -or
                $shutdown.sequence -le $ready.sequence -or $workerLost.ContainsKey([string]$incarnation)) {
                throw 'Missing complete worker footer or clean worker shutdown'
            }
            $rows = if ($recordsForWorker.Count -gt 1) { $recordsForWorker[0..($recordsForWorker.Count-2)] }
            Assert-ObservationSequence @($rows) $end.attemptedRecords $end.writtenRecords $end.droppedRecords
        }
        $sequence = 0
        $observations = @(
            foreach ($row in $rows) {
                $sequence++
                if ($row.kind -cne 'worker_completion' -or $row.schemaVersion -ne 1 -or
                    $row.pid -ne $record.pid -or $row.incarnation -ne $incarnation -or $row.sequence -ne $sequence) {
                    throw 'Worker completion producer identity mismatch'
                }
                Assert-ObservationId $row.requestId 'worker request'
                Assert-ObservationId $row.outcome 'worker outcome'
                Assert-ObservationNumber $row.requestTick 'worker request tick' 1
                $key = "$incarnation/$($row.requestId)"
                $hostEvent = $hostWorker[$key]
                if (!$hostEvent -or $hostEvent.requestTick -ne $row.requestTick -or
                    $null -eq $hostEvent.workerPid -or $hostEvent.workerPid -ne $record.pid -or
                    $hostEvent.sequence -le $ready.sequence -or
                    (!$isInterrupted -and $hostEvent.sequence -ge $shutdown.sequence) -or
                    $joinedTicks.ContainsKey($key)) { throw 'Worker PID, request or tick correlation mismatch' }
                $joinedTicks[$key] = $hostEvent.tick
                $values = Read-ObservedWorkerReplyValues $row ([string]$record.identity)
                if ($values) {
                    $validated = $validatedWorkerReplies[$key]
                    if ($validated -and ($values.direction -ne $validated.direction -or
                        $values.contactAck -ne [int]$validated.contactAck)) {
                        throw 'Independent worker reply disagrees with the validated worker reply'
                    }
                    $workerReplyValues.Add($values)
                    if ($openedDisplay -and !$isInterrupted -and $validated -and $hostEvent.outcome -ceq 'reply' -and
                        [string]$hostEvent.returnedRequestId -ceq $row.requestId -and $hostEvent.returnedIncarnation -eq $incarnation) {
                        $displayWorkers.Add(@{
                            hostProcess=$records.Host.identity; workerProcess=$record.identity; disposition='validated'
                            exchange=$hostEvent; completion=$row; workerReplyValues=$values; validatedWorkerReply=$validated
                        })
                    }
                }
                if ($isInterrupted) {
                    if ($hostEvent.tick -ge $interrupted.qualification.tick -or $hostEvent.sequence -le $ready.sequence -or
                        $hostEvent.sequence -ge $interrupted.loss.sequence) {
                        throw 'Unproven pre-interruption committed prefix'
                    }
                    $link = @{requestId=$row.requestId;requestTick=$row.requestTick;hostTick=$hostEvent.tick}
                    if (Test-ObservedWorkerCommit $hostEvent $row $lane) { $prefix.Add($link) }
                    else {
                        $observedLane = $lane[[string]$hostEvent.tick]
                        $sameReply = $row.outcome -ceq 'reply' -and $hostEvent.outcome -ceq 'reply' -and
                            [string]$hostEvent.returnedRequestId -ceq $row.requestId -and $hostEvent.returnedIncarnation -eq $incarnation
                        $sameFault = $row.outcome -cin 'module','trap','fuel','deadline','refused','internal' -and $hostEvent.outcome -ceq 'fault'
                        if ((!$sameReply -and !$sameFault) -or !$observedLane -or $null -eq $observedLane.beforeXMm -or
                            $null -eq $observedLane.afterXMm -or $observedLane.beforeXMm -ne $observedLane.afterXMm) {
                            throw 'Unproven pre-interruption committed prefix'
                        }
                        $prefixWithoutLaneMotion.Add($link)
                    }
                    continue
                }
                if ($interrupted -and $incarnation -eq $interrupted.launcher.replacementIncarnation -and
                    $record.identity -eq $interrupted.launcher.replacementProcess -and
                    $hostEvent.sequence -eq $interrupted.launcher.recoveredExchangeSequence -and
                    $ready.sequence -gt $interrupted.loss.sequence -and
                    $hostEvent.tick -gt $checkpointTicks['worker-interrupted'] -and
                    $hostEvent.tick -le $checkpointTicks['fresh-worker-control'] -and
                    (Test-ObservedWorkerCommit $hostEvent $row $lane)) {
                    $fresh = @{incarnation=$incarnation;process=[string]$record.identity;requestId=$row.requestId;hostTick=$hostEvent.tick}
                }
                $checkpoint = $authority | Where-Object tick -GE $hostEvent.tick | Select-Object -First 1
                if ($checkpoint) {
                    $links.Add(@{sample=$checkpoint.sample;tick=$checkpoint.tick;requestId=$row.requestId
                        requestTick=$row.requestTick;incarnation=$incarnation})
                    @{requestId=$row.requestId;requestTick=$row.requestTick;outcome=$row.outcome}
                }
            }
        )
        if ($isInterrupted) { continue }
        if (!$observations.Count) { throw 'Worker incarnation has no matched checkpoint observations' }
        $manifest.workers[[string]$incarnation] = [string]$record.identity
        @{schemaVersion=1;runId=$manifest.runId;sessionId=$manifest.sessionId;process=[string]$record.identity
          droppedRecords=$end.droppedRecords;incarnation=$incarnation;rows=$observations}
    }
    if ($interrupted -and (!$prefix.Count -or !$fresh)) { throw 'Missing verified interrupted prefix or fresh post-restart commit' }
    foreach ($key in $hostWorker.Keys) {
        $event = $hostWorker[$key]
        if ($event.tick -le $lastTick -and $event.outcome -cin 'reply','fault' -and !$joinedTicks.ContainsKey($key)) {
            # The earlier interruption join proves this exact exit had no reply.
            if ($interrupted -and $event.sequence -eq $interrupted.event.sequence -and
                $key -ceq "$($interrupted.proof.incarnation)/$($interrupted.proof.requestId)" -and
                $event.outcome -ceq 'fault' -and $event.failure.kind -ceq 'exited') {
                continue
            }
            throw 'Missing independently observed worker completion'
        }
    }
    $hostTrace = @{schemaVersion=1;runId=$manifest.runId;sessionId=$manifest.sessionId;process=$manifest.processes.authority
        droppedRecords=$footer.droppedRecords;rows=$authority.ToArray();workerLinks=$links.ToArray()}
    $capture = Join-LiveObservation -Manifest $manifest -HostTrace $hostTrace -ClientTraces @($clientTraces) -WorkerTraces @($workerTraces) -Expected $Expected
    foreach ($row in $capture.worker) { $row['hostTick'] = $joinedTicks["$($row.incarnation)/$($row.requestId)"] }
    if ($controlEvidence.Count) { $capture['nativeControls'] = $controlEvidence }
    if ($hostInputCollected.Count) { $capture['hostInputCollected'] = $hostInputCollected.ToArray() }
    if ($appliedLaneInputs.Count) { $capture['appliedLaneInputs'] = $appliedLaneInputs.ToArray() }
    if ($records.BClean.stopDiagnostics.verdict -ceq 'crash-exit') {
        $capture['crashedClientTiming'] = @{
            role='BClean'; process=$manifest.processes.BClean; status='identity-header-only'
            timingFooterVerified=$false
        }
    }
    if ($committedDirections.Count) { $capture['committedDirections'] = $committedDirections.ToArray() }
    if ($validatedWorkerReplies.Count) { $capture['validatedWorkerReplies'] = @($validatedWorkerReplies.Values) }
    if ($workerReplyValues.Count) { $capture['workerReplyValues'] = $workerReplyValues.ToArray() }
    if ($interrupted) {
        $capture['interruptedWorker'] = [ordered]@{
            status='incomplete-prefix-only'; terminalRecordPresent=$false; incarnation=$interrupted.proof.incarnation
            qualificationSequence=$interrupted.qualification.sequence; exchangeSequence=$interrupted.event.sequence
            committedPrefix=$prefix.ToArray(); observedWithoutLaneMotion=$prefixWithoutLaneMotion.ToArray(); restart=$fresh
        }
    }
    if ($openedDisplay) {
        $journal = @{Header=$hostLog[0]; Rows=$hostRows; Footer=$footer}
        $capture['viewerDisplay'] = Confirm-LiveFullDisplayTrace $openedDisplay $Launcher $journal $records $displayRecipients $displayWorkers
        if ($openedDisplay.SplitDisplay) {
            $capture.viewerDisplay['MovementRestoration'] = Confirm-LiveSplitDisplayRestoration `
                $Launcher.anchorTick $controlEvidence $appliedLaneInputs.ToArray() $clients $Expected
        }
    }
    $capture['clientViews'] = @(
        foreach ($role in 'A','B','BClean','BCrash') {
            $view = $clients[$role].view
            @{role=$role;process=$manifest.processes[$role];tick=$view.tick;bodyId=$view.bodyId}
        }
    )
    $capture
}
