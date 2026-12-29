#Requires -Version 7.2
$qa9OraclePath = Join-Path $PSScriptRoot 'expected.psd1'

function Assert-QA9Row($Row, [System.Collections.IDictionary] $Expected, [string] $Where) {
    if ($Row -isnot [System.Collections.IDictionary]) { throw "$Where missing typed row" }
    foreach ($field in $Expected.Keys) {
        if (!$Row.Contains($field)) { throw "$Where missing $field" }
        $actual = $Row[$field]
        $value = $Expected[$field]
        if ($value -is [ValueType] -and $value -isnot [bool] -and $actual -isnot [int] -and $actual -isnot [long]) {
            throw "$Where invalid integer $field"
        }
        if ($value -is [bool] -and $actual -isnot [bool]) { throw "$Where invalid boolean $field" }
        if ($value -is [string] -and $actual -isnot [string]) { throw "$Where invalid label $field" }
        if ($actual -is [array] -or $actual -is [System.Collections.IDictionary] -or $actual -cne $value) {
            throw "$Where differs in $field"
        }
    }
}

function Read-QA9Id($Value, [string] $Where) {
    if (($Value -isnot [int] -and $Value -isnot [long]) -or $Value -le 0) {
        throw "$Where requires a positive integer"
    }
    [long]$Value
}

function Read-QA9Stream($Capture, $Manifest, $Evidence, [string] $Name, [string] $Role, [int] $Count = -1) {
    $stream = $Capture[$Name]
    Assert-QA9Row $stream @{
        Run = $Manifest.Run; Session = $Manifest.Session; Process = $Manifest.Processes[$Role]
        Role = $Role; Complete = $true; Dropped = 0
    } "$Name envelope"
    $source = $Manifest.Sources[$Name]
    if ($source -isnot [string] -or $source -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9._-]{0,127}\z') { throw "$Name missing frozen public source identity" }
    Assert-QA9Row $stream @{ Source = $source } "$Name envelope"
    if ($stream.Rows -isnot [array] -or ($Count -ge 0 -and $stream.Rows.Count -ne $Count)) { throw "$Name row count must be $Count" }
    $witness = $Evidence[$Name]
    Assert-QA9Row $witness @{
        Run = $Manifest.Run; Session = $Manifest.Session; Process = $Manifest.Processes[$Role]; Source = $source
    } "$Name independent source"
    if ($Role -ceq 'Authority') {
        $binding = @{ AuthorityCapture = $Manifest.AuthorityCapture }
        Assert-QA9Row $stream $binding "$Name envelope"
        Assert-QA9Row $witness ($binding + @{ Complete = $true; Dropped = 0 }) "$Name independent source"
    }
    if ($witness.Sequences -isnot [array] -or $witness.Sequences.Count -ne $stream.Rows.Count) { throw "$Name independent source count mismatch" }
    $eligible = [Collections.Generic.HashSet[long]]::new()
    foreach ($sequence in $witness.Sequences) {
        $reference = Read-QA9Id $sequence "$Name independently observed sequence"
        if (!$eligible.Add($reference)) { throw "$Name independent source contains duplicate sequence" }
    }
    $references = [Collections.Generic.HashSet[long]]::new()
    foreach ($row in $stream.Rows) {
        if ($row -isnot [System.Collections.IDictionary]) { throw "$Name missing typed row" }
        $reference = Read-QA9Id $row.SourceSequence "$Name observed source sequence"
        if (!$references.Add($reference)) { throw "$Name duplicate observed source sequence" }
        if (!$eligible.Contains($reference)) { throw "$Name source sequence was not independently observed" }
    }
    ,$stream.Rows
}

function Read-QA16Event($value) {
    if (($value -isnot [int] -and $value -isnot [long]) -or $value -lt 0 -or $value -gt 4) {
        throw 'Raw arrival event must be an integer from 0 to 4'
    }
    [int]$value
}

function Compare-QA9Leg([string] $Leg, $Oracle, $Manifest, $Capture, $Evidence) {
    Assert-QA9Row $Capture @{ SchemaVersion = $Oracle.SchemaVersion; Scope = $Oracle.Scope; Leg = $Leg } 'capture'
    foreach ($name in 'Run','Session','Body','Anchor','FirstSequence','FinalTick') {
        $null = Read-QA9Id $Manifest[$name] "manifest $name"
    }
    $processes = foreach ($role in 'Authority','Worker','A','B') {
        Read-QA9Id $Manifest.Processes[$role] "manifest $role process"
    }
    $a = Read-QA9Id $Manifest.Players.A 'manifest A player'
    $b = Read-QA9Id $Manifest.Players.B 'manifest B player'
    $epochA = Read-QA9Id $Manifest.Epochs.A 'manifest A epoch'
    $epochB = Read-QA9Id $Manifest.Epochs.B 'manifest B epoch'
    $peer = Read-QA9Id $Manifest.Peers.A 'manifest A peer'
    if ($Manifest.AuthorityCapture -isnot [string] -or
        $Manifest.AuthorityCapture -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9._-]{0,127}\z') {
        throw 'Manifest missing pinned native authority capture'
    }
    if (@($processes | Sort-Object -Unique).Count -ne 4 -or $a -eq $b) { throw 'Manifest roles are aliased' }
    $anchor = [long]$Manifest.Anchor
    $last = [long]$Manifest.FinalTick
    $s = [long]$Manifest.FirstSequence
    if ($anchor -le 4 -or $anchor -gt [long]::MaxValue - $Oracle.FinalOffset -or
        $s -gt [long]::MaxValue - 4) { throw 'Invalid frozen tick/sequence window' }
    if ($last -ne $anchor + $Oracle.FinalOffset) { throw 'FinalTick must equal segment T plus 57' }
    $span = $Oracle.FinalOffset + 1
    $plan = $Oracle.Legs[$Leg]
    $makeOffer = {
        param([int] $I)
        @{ Event = $I; Player = $a; Epoch = $epochA; Sequence = $s + $I
           Target = $anchor + $Oracle.TargetOffsets[$I]; Direction = 1 }
    }

    $confirmations = Read-QA9Stream $Capture $Manifest $Evidence Confirmations A
    $offers = Read-QA9Stream $Capture $Manifest $Evidence Offers A 5
    $arrivals = Read-QA9Stream $Capture $Manifest $Evidence RawArrivals Authority
    $slots = Read-QA9Stream $Capture $Manifest $Evidence SourceSlots Authority 5
    $decisions = Read-QA9Stream $Capture $Manifest $Evidence Decisions Authority 5
    $retryDispositions = Read-QA9Stream $Capture $Manifest $Evidence RetryDispositions Authority
    $confirmedByRef = @{}
    foreach ($confirmation in $confirmations) {
        $tick = Read-QA9Id $confirmation.Tick 'confirmation tick'
        Assert-QA9Row $confirmation @{ Player = $a; Epoch = $epochA; Tick = $tick } 'confirmation'
        $confirmedByRef[[long]$confirmation.SourceSequence] = $confirmation
    }

    $originals = @{}
    $retryByRef = @{}
    $previousRef = 0
    $previousTick = 0
    $previousArrivalOrdinal = 0
    foreach ($arrival in $arrivals) {
        $i = Read-QA16Event $arrival.Event
        $key = & $makeOffer $i
        $ref = [long]$arrival.SourceSequence
        $received = Read-QA9Id $arrival.Tick 'raw arrival tick'
        $arrivalOrdinal = Read-QA9Id $arrival.ArrivalOrdinal 'native arrival ordinal'
        if ($ref -le $previousRef -or $received -lt $previousTick -or $arrivalOrdinal -le $previousArrivalOrdinal) {
            throw 'Raw arrival order is invalid'
        }
        $previousRef = $ref
        $previousTick = $received
        $previousArrivalOrdinal = $arrivalOrdinal
        Assert-QA9Row $arrival ($key + @{ Peer = $peer; OfferRef = [long]$offers[$i].SourceSequence }) "raw arrival $ref"
        if ($arrival.Kind -ceq 'original') {
            if ($originals.ContainsKey($i)) { throw "Duplicate original for event $i" }
            $originals[$i] = $arrival
        } elseif ($arrival.Kind -ceq 'retry') {
            if (!$originals.ContainsKey($i)) { throw "Retry precedes original for event $i" }
            $retryByRef[$ref] = $arrival
        } else { throw "Unknown raw arrival kind for event $i" }
    }

    if ($retryByRef.Count -ne $retryDispositions.Count) { throw 'Retry disposition count mismatch' }
    foreach ($row in $retryDispositions) {
        $ref = Read-QA9Id $row.RawRef 'retry raw reference'
        if (!$retryByRef.ContainsKey($ref)) { throw 'Retry disposition has no distinct raw source' }
        $arrival = $retryByRef[$ref]
        $i = [int]$arrival.Event
        Assert-QA9Row $row ((& $makeOffer $i) + @{
            Peer = $peer; RawRef = $ref; ArrivalOrdinal = [long]$arrival.ArrivalOrdinal
            OriginalRawRef = [long]$originals[$i].SourceSequence
            OriginalArrivalOrdinal = [long]$originals[$i].ArrivalOrdinal; Disposition = 'excluded-retry'
        }) "ordinary retry $ref"
        $retryTick = Read-QA9Id $row.Tick 'retry disposition tick'
        if ($row.SourceSequence -le $ref -or $retryTick -lt $arrival.Tick -or $retryTick -gt $last) {
            throw 'Retry disposition does not follow raw arrival within the drain'
        }
        $retryByRef.Remove($ref)
    }

    $previousOfferRef = 0
    for ($i = 0; $i -lt 5; $i++) {
        $offer = $offers[$i]
        if ($offer.SourceSequence -le $previousOfferRef) { throw 'Client offers are out of source order' }
        $previousOfferRef = $offer.SourceSequence
        $key = & $makeOffer $i
        $eligibility = $anchor + $Oracle.EligibilityOffsets[$i]
        $slotTick = $anchor + $Oracle.Sources[$i]
        Assert-QA9Row $offer ($key + @{ EligibleFrom = $eligibility }) "offer $i"
        $confirmationRef = Read-QA9Id $offer.ConfirmationRef "offer $i confirmation reference"
        $confirmedTick = Read-QA9Id $offer.ConfirmedTick "offer $i confirmed tick"
        $prior = $confirmedByRef[$confirmationRef]
        if ($null -eq $prior -or $prior.Tick -ne $confirmedTick -or $confirmationRef -ge $offer.SourceSequence) {
            throw "Offer $i lacks matching prior confirmation"
        }
        if ($confirmedTick -lt $eligibility -or $confirmedTick -gt $slotTick) { throw "Offer $i outside formation window" }
        foreach ($observed in $confirmations) {
            if ($observed.SourceSequence -gt $confirmationRef -and $observed.SourceSequence -lt $offer.SourceSequence) {
                throw "Offer $i does not use latest prior confirmation"
            }
        }
        if (!$originals.ContainsKey($i)) { throw "Missing original for source slot $i" }
        $original = $originals[$i]
        $slot = $slots[$i]
        if ($original.Tick -gt $slotTick -or $original.SourceSequence -ge $slot.SourceSequence) {
            throw "Original arrived too late for source slot $i"
        }
        $sourceIdentity = @{ Peer = $peer; RawRef = [long]$original.SourceSequence; ArrivalOrdinal = [long]$original.ArrivalOrdinal }
        Assert-QA9Row $slot ($key + $sourceIdentity + @{ Tick = $slotTick }) "source slot $i"
        Assert-QA9Row $decisions[$i] ($key + $sourceIdentity + @{
            Tick = $slotTick; SourceSlotRef = [long]$slot.SourceSequence
            Lost = ($i -cnotin $plan.Surviving)
        }) "decision $i"
        if ($slot.SourceSequence -ge $decisions[$i].SourceSequence) { throw "Decision precedes source slot $i" }
        if ($i -gt 0 -and ($slots[$i - 1].SourceSequence -ge $slot.SourceSequence -or
            $decisions[$i - 1].SourceSequence -ge $decisions[$i].SourceSequence)) {
            throw "Source slots or decisions are out of recorded order at event $i"
        }
    }

    $intake = Read-QA9Stream $Capture $Manifest $Evidence Intake Authority $plan.Intake.Count
    $queue = Read-QA9Stream $Capture $Manifest $Evidence Queue Authority $plan.Intake.Count
    $collected = Read-QA9Stream $Capture $Manifest $Evidence Collected Authority $plan.Intake.Count
    $callbacks = Read-QA9Stream $Capture $Manifest $Evidence HostInputCollected Authority $plan.Intake.Count
    $dispositions = Read-QA9Stream $Capture $Manifest $Evidence Dispositions Authority $plan.Intake.Count
    $dispositionsByOrdinal = @{}
    $previousTerminal = $null
    foreach ($terminal in $dispositions) {
        $ordinal = $terminal.Ordinal
        if (($ordinal -isnot [int] -and $ordinal -isnot [long]) -or
            $ordinal -lt 0 -or $ordinal -ge $plan.Intake.Count -or $dispositionsByOrdinal.ContainsKey([long]$ordinal)) {
            throw 'Invalid or duplicate terminal release ordinal'
        }
        if ($previousTerminal -and ($terminal.SourceSequence -le $previousTerminal.SourceSequence -or
            $terminal.Tick -lt $previousTerminal.Tick)) {
            throw 'Terminal disposition observation order differs from the journal'
        }
        $dispositionsByOrdinal[[long]$ordinal] = $terminal
        $previousTerminal = $terminal
    }
    $callbacksByRef = @{}
    $previousCallbackRef = 0
    foreach ($callback in $callbacks) {
        $nativeRef = [long]$callback.SourceSequence
        if ($nativeRef -le $previousCallbackRef) { throw 'Native callback inventory is out of source order' }
        $callbacksByRef[$nativeRef] = $callback
        $previousCallbackRef = $nativeRef
    }
    $nativeLinks = $Evidence.Collected.CallbackLinks
    if ($nativeLinks -isnot [System.Collections.IDictionary] -or $nativeLinks.Count -ne $plan.Intake.Count) {
        throw 'Independent native callback link inventory mismatch'
    }
    $previous = @{}
    for ($ordinal = 0; $ordinal -lt $plan.Intake.Count; $ordinal++) {
        $event,$copy,$release = $plan.Intake[$ordinal].Split(' ') | ForEach-Object { [int]$_ }
        $row = & $makeOffer $event
        $row.Peer = $peer
        $row.Ordinal = $ordinal
        $row.Copy = $copy
        $row.PlannedTick = $anchor + $release
        $row.InputKind = 'scheduled'
        $row.RawRef = [long]$originals[$event].SourceSequence
        $row.ArrivalOrdinal = [long]$originals[$event].ArrivalOrdinal
        $row.SourceSlotRef = [long]$slots[$event].SourceSequence
        $row.DecisionRef = [long]$decisions[$event].SourceSequence
        Assert-QA9Row $intake[$ordinal] ($row + @{ Tick = $row.PlannedTick }) "intake $ordinal"
        $row.IntakeRef = [long]$intake[$ordinal].SourceSequence
        Assert-QA9Row $queue[$ordinal] ($row + @{ Tick = $row.PlannedTick }) "queue $ordinal"
        $frontier = Read-QA9Id $queue[$ordinal].LastCollected "queue $ordinal last collected tick"
        if ($frontier -ge $row.Target -or $row.Target - $frontier -gt $Oracle.Window -or $frontier -gt $row.PlannedTick) {
            throw "Queue $ordinal outside authority window"
        }
        $row.QueueRef = [long]$queue[$ordinal].SourceSequence
        if ($row.DecisionRef -ge $row.IntakeRef -or $row.IntakeRef -ge $row.QueueRef) {
            throw "Decision, release and queue links are out of order for intake $ordinal"
        }

        $collect = $collected[$ordinal]
        $row.CallbackRef = Read-QA9Id $collect.CallbackRef "collected $ordinal native callbackRef"
        if (!$callbacksByRef.ContainsKey($row.CallbackRef)) { throw "Collected $ordinal refers to an absent or reused native callback" }
        $callback = $callbacksByRef[$row.CallbackRef]
        $callbacksByRef.Remove($row.CallbackRef)
        $collectionTick = Read-QA9Id $callback.Tick "ordinary Collect $ordinal tick"
        Assert-QA9Row $callback @{
            Tick = $collectionTick; Peer = $peer; Player = $row.Player; Epoch = $row.Epoch
            Sequence = $row.Sequence; Target = $row.Target
        } "ordinary Collect $ordinal"
        Assert-QA9Row $collect ($row + @{ Tick = $collectionTick }) "collected $ordinal"
        $row.CollectRef = [long]$collect.SourceSequence
        $nativeRef = Read-QA9Id $nativeLinks[[string]$row.CollectRef] "collected $ordinal independent callbackRef"
        if ($nativeRef -ne $row.CallbackRef) { throw "Collected $ordinal callbackRef differs from independent native link" }
        if (!$dispositionsByOrdinal.ContainsKey([long]$ordinal)) { throw "Missing terminal disposition for release $ordinal" }
        $disposition = $dispositionsByOrdinal[[long]$ordinal]
        $dispositionTick = Read-QA9Id $disposition.Tick "disposition $ordinal tick"
        $row.Disposition = if ($copy -eq 0) { 'selected' } else { 'coalesced' }
        Assert-QA9Row $disposition $row "disposition $ordinal"

        if ($collectionTick -lt $row.PlannedTick -or $collectionTick -gt $row.Target -or
            $dispositionTick -lt $collectionTick -or $dispositionTick -gt $last) {
            throw "Observed Collect or disposition tick out of order for release $ordinal"
        }
        if ($row.QueueRef -ge $row.CallbackRef -or $row.CallbackRef -ge $row.CollectRef -or
            $row.CollectRef -ge $disposition.SourceSequence) {
            throw "Native callback and trial Collect links out of order for release $ordinal"
        }

        $stages = @{
            Intake = $intake[$ordinal]; Queue = $queue[$ordinal]; HostInputCollected = $callback
            Collected = $collect
        }
        foreach ($stage in $stages.Keys) {
            $current = $stages[$stage]
            $prior = $previous[$stage]
            if ($null -ne $prior -and ($current.SourceSequence -le $prior.SourceSequence -or $current.Tick -lt $prior.Tick)) {
                throw "$stage observation order differs at release $ordinal"
            }
            $previous[$stage] = $current
        }
    }

    if ($callbacksByRef.Count) { throw 'Unpaired native trial callback remains' }

    # Audit the common journal without using it to reorder any scored stream.
    $journal = [Collections.Generic.SortedDictionary[long,long]]::new()
    foreach ($record in ($arrivals + $slots + $decisions + $retryDispositions + $intake + $queue + $callbacks + $collected + $dispositions)) {
        $ref = [long]$record.SourceSequence
        if ($journal.ContainsKey($ref)) { throw "Authority journal source sequence $ref aliases distinct observations" }
        $journal.Add($ref, [long]$record.Tick)
    }
    $priorTick = 0
    foreach ($tick in $journal.Values) {
        if ($tick -lt $priorTick) { throw 'Authority journal tick order disagrees with observed source sequence' }
        $priorTick = $tick
    }

    $n = $plan.Surviving.Count
    $outcomes = Read-QA9Stream $Capture $Manifest $Evidence Outcomes A $n

    $requests = @{}
    $seenRequests = [Collections.Generic.HashSet[long]]::new()
    for ($j = 0; $j -lt $n; $j++) {
        $i = $plan.Surviving[$j]
        $event = & $makeOffer $i
        Assert-QA9Row $outcomes[$j] @{
            Epoch = $event.Epoch; Sequence = $event.Sequence; Tick = $event.Target; Refusal = $null
        } "outcome $i"
        $request = Read-QA9Id $outcomes[$j].Request "outcome $i request"
        if (!$seenRequests.Add($request)) { throw "outcome $i repeated request" }

        $requests[[long]$event.Target] = $request
    }

    # Host and independent worker streams retain non-moving exchanges too.
    $replies = Read-QA9Stream $Capture $Manifest $Evidence WorkerReplies Worker
    $hostExchanges = Read-QA9Stream $Capture $Manifest $Evidence HostExchanges Authority
    if ($replies.Count -ne $hostExchanges.Count) { throw 'Host/worker exchange count mismatch' }
    $byTick = @{}
    $exchangeIds = [Collections.Generic.HashSet[long]]::new()
    $lastExchange = $anchor - 1
    for ($j = 0; $j -lt $hostExchanges.Count; $j++) {
        $h = $hostExchanges[$j]
        $tick = Read-QA9Id $h.Tick 'host exchange tick'
        $request = Read-QA9Id $h.Request 'host exchange request'
        $incarnation = Read-QA9Id $h.Incarnation 'host exchange incarnation'
        if ($tick -le $lastExchange -or $tick -gt $last -or !$exchangeIds.Add($request)) {
            throw 'Host exchange order, range or identity mismatch'
        }
        Assert-QA9Row $h @{ ReturnedRequest = $request; ReturnedIncarnation = $incarnation; Outcome = 'reply' } "host exchange $tick"
        Assert-QA9Row $replies[$j] @{ Tick = $tick; Request = $request; Incarnation = $incarnation; Outcome = 'reply' } "worker exchange $tick"
        $byTick[$tick] = $replies[$j]
        $lastExchange = $tick
    }
    foreach ($tick in $requests.Keys) {
        Assert-QA9Row $byTick[$tick] @{ Request = $requests[$tick]; Direction = 1 } "worker move $tick"
    }
    $authority = Read-QA9Stream $Capture $Manifest $Evidence Authority Authority $span
    $viewsA = Read-QA9Stream $Capture $Manifest $Evidence ViewsA A $span
    $viewsB = Read-QA9Stream $Capture $Manifest $Evidence ViewsB B $span
    $cueTick = $anchor + $plan.CueOffset
    $beginTick = $anchor + $plan.BeginOffset
    $ack = Read-QA9Stream $Capture $Manifest $Evidence CueAcknowledgements Authority 1
    $hostCues = Read-QA9Stream $Capture $Manifest $Evidence HostCues Authority 1
    $cuesA = Read-QA9Stream $Capture $Manifest $Evidence CuesA A 1
    $cuesB = Read-QA9Stream $Capture $Manifest $Evidence CuesB B 1
    $cueId = Read-QA9Id $hostCues[0].Cue 'authority cue'
    $cue = @{ Tick = $cueTick; Body = $Manifest.Body; Cue = $cueId }
    Assert-QA9Row $hostCues[0] $cue 'authority cue'
    $cueRequest = Read-QA9Id $ack[0].Request 'contact acknowledgement request'
    Assert-QA9Row $ack[0] @{
        Tick = $cueTick; Body = $Manifest.Body; Cue = $cueId; BeginTick = $beginTick; Outcome = 'acknowledged'
    } 'contact acknowledgement'
    Assert-QA9Row $byTick[$cueTick] @{ Request = $cueRequest; Incarnation = $ack[0].Incarnation } 'acknowledging worker'
    if ($Leg -ceq 'impaired') {
        if ($requests.ContainsKey($cueTick)) { throw 'Neutral cue must have no movement request' }
        Assert-QA9Row $byTick[$cueTick] @{ Direction = 0; ContactAck = 1 } 'neutral worker acknowledgement'
        Assert-QA9Row $ack[0] @{ Direction = 0; ContactAck = $true } 'validated neutral contact'
    }
    $cue.Epoch = $epochA
    Assert-QA9Row $cuesA[0] $cue 'A cue'
    $cue.Epoch = $epochB
    Assert-QA9Row $cuesB[0] $cue 'B cue'

    $previousX = -100
    $previousRevision = $null
    for ($offset = 0; $offset -lt $span; $offset++) {
        $tick = $anchor + $offset
        $x = if ($offset -lt 12) { -100 } else { $plan.X[[Math]::Min($offset - 12,4)] }
        $contacts = [int]($tick -ge $beginTick)
        $request = $requests[$tick]
        $state = @{ Tick = $tick; Body = $Manifest.Body; Owner = $a; X = $x; Y = 0; Z = 0; Contacts = $contacts }
        $commit = $state.Clone()
        $commit.BeforeX = $previousX
        $commit.Began = ($tick -eq $beginTick)
        $commit.Request = $request
        $commit.CommittedDirection = if ($null -ne $request) { 1 }
        Assert-QA9Row $authority[$offset] $commit "authority tick $tick"
        $revision = Read-QA9Id $authority[$offset].Revision "authority revision at $tick"
        $progress = $x -ne $previousX -or $tick -eq $cueTick
        if ($null -ne $previousRevision -and
            ((!$progress -and $revision -ne $previousRevision) -or
             ($progress -and $revision -le $previousRevision))) { throw "authority revision mismatch at $tick" }
        $state.Revision = $revision
        $state.Epoch = $epochA
        Assert-QA9Row $viewsA[$offset] $state "A tick $tick"
        $state.Epoch = $epochB
        Assert-QA9Row $viewsB[$offset] $state "B tick $tick"
        $previousX = $x
        $previousRevision = $revision
    }
    [pscustomobject]@{ Leg = $Leg; Run = $Manifest.Run; Intake = $intake.Count; Collected = $collected.Count; Effects = $n; CueTick = $cueTick; FinalTick = $last; SamplesPerRole = $span }
}

function Compare-QA9Gameplay(
    [System.Collections.IDictionary] $Manifest,
    [System.Collections.IDictionary] $Captures,
    [System.Collections.IDictionary] $ObservedReferences
) {
    if ($ObservedReferences.Count -ne 2 -or !$ObservedReferences.impaired -or !$ObservedReferences.zero) {
        throw 'Require independent source references for both legs'
    }
    $oracle = Import-PowerShellDataFile -LiteralPath $qa9OraclePath
    if ($Manifest.Count -ne 2 -or $Captures.Count -ne 2 -or !$Manifest.impaired -or !$Manifest.zero -or
        !$Captures.impaired -or !$Captures.zero -or $Manifest.impaired.Run -eq $Manifest.zero.Run -or
        $Manifest.impaired.Session -eq $Manifest.zero.Session -or
        $Manifest.impaired.AuthorityCapture -ceq $Manifest.zero.AuthorityCapture) { throw 'Require distinct pinned impaired and zero legs' }
    $results = @(foreach ($leg in 'impaired','zero') {
        Compare-QA9Leg $leg $oracle $Manifest[$leg] $Captures[$leg] $ObservedReferences[$leg]
    })
    [pscustomobject]@{ Result = 'pass'; Scope = 'normalized-comparison-only'; Legs = $results }
}
