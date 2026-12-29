#Requires -Version 7.2
$ev47Root = $PSScriptRoot

# RP35 consumes ordinary case-insensitive PowerShell hashtables. Recover that
# contract from the JSON byte boundary without accepting case-aliased keys.
function ConvertFrom-EV48JsonShape($Value) {
    if ($Value -is [Collections.IDictionary]) {
        $record=@{}
        foreach ($key in $Value.Keys) {
            if ($record.ContainsKey($key)) { throw "Case-aliased JSON field: $key" }
            $record[$key]=ConvertFrom-EV48JsonShape $Value[$key]
        }
        return $record
    }
    if ($Value -is [array]) {
        $items=[Collections.Generic.List[object]]::new()
        foreach ($item in $Value) { $items.Add((ConvertFrom-EV48JsonShape $item)) }
        return ,$items.ToArray()
    }
    $Value
}

function Read-EV47PinnedDocument([string]$Path, [string]$Digest, [string]$Label) {
    if ($Digest -cnotmatch '\A[0-9A-F]{64}\z' -or !$Path) { throw "Missing independent $Label file pin" }
    $bytes = [IO.File]::ReadAllBytes($Path)
    if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) -cne $Digest) {
        throw "Independent $Label file pin differs"
    }
    $json = [Text.UTF8Encoding]::new($false,$true).GetString($bytes).TrimStart([char]0xfeff)
    $value = ConvertFrom-Json -InputObject $json -AsHashtable -Depth 64 -ErrorAction Stop
    if ($value -isnot [Collections.IDictionary]) { throw "Missing typed $Label document" }
    ConvertFrom-EV48JsonShape $value
}

function Assert-EV47CodePin([string]$Path, [string]$Digest) {
    if ((Get-FileHash -LiteralPath $Path -ErrorAction Stop).Hash -cne $Digest) { throw "Released EV47 dependency differs: $Path" }
}

function ConvertTo-EV47Capture($Projection, $Manifest, $Origins, [string]$Leg) {
    if ($Projection.Scope -cne 'public-row-projection-only' -or
        $Projection.ReadyForComparison -isnot [bool] -or $Projection.ReadyForComparison -or
        $Projection.Leg -cne $Leg -or $Projection.FinalTick -ne $Manifest.FinalTick) {
        throw "Unexpected $Leg projected scope or final tick"
    }
    if (!$Projection.Readback -or $Projection.Readback.Missing -isnot [array] -or $Projection.Readback.Missing.Count) {
        throw "Incomplete $Leg projection: $($Projection.Readback.Missing -join '; ')"
    }

    $readback = $Projection.Readback
    $hostRows = $readback.Authority
    $offers = @(foreach ($offer in $readback.ClientA.Offers) {
        $original = @($hostRows.RawArrivals | Where-Object { $_.Kind -ceq 'original' -and $_.OfferRef -eq $offer.SourceSequence })
        if ($original.Count -ne 1) { throw "$Leg offer has no unique original arrival reference" }
        $row = @{}
        foreach ($key in $offer.Keys) { $row[$key] = $offer[$key] }
        if ($row.ContainsKey('Event') -and $row.Event -cne $original[0].Event) { throw "$Leg original arrival event differs" }
        $row.Event = $original[0].Event
        $row
    })
    $groups = [ordered]@{
        Confirmations=@('A',$readback.ClientA.Confirmations); Offers=@('A',$offers)
        RawArrivals=@('Authority',$hostRows.RawArrivals); SourceSlots=@('Authority',$hostRows.SourceSlots)
        RetryDispositions=@('Authority',$hostRows.RetryDispositions); Decisions=@('Authority',$hostRows.Decisions)
        Intake=@('Authority',$hostRows.Intake); Queue=@('Authority',$hostRows.Queue)
        Collected=@('Authority',$Projection.Collected); HostInputCollected=@('Authority',$Projection.HostInputCollected)
        Dispositions=@('Authority',$hostRows.Dispositions); Outcomes=@('A',$readback.ClientA.Outcomes)
        WorkerReplies=@('Worker',$Projection.WorkerReplies); HostExchanges=@('Authority',$hostRows.HostExchanges)
        CueAcknowledgements=@('Authority',$Projection.CueAcknowledgements); Authority=@('Authority',$Projection.Coverage.Host)
        ViewsA=@('A',$Projection.Coverage.A); ViewsB=@('B',$Projection.Coverage.B)
        HostCues=@('Authority',$Projection.HostCues); CuesA=@('A',$Projection.CuesA); CuesB=@('B',$Projection.CuesB)
    }
    $capture = @{ SchemaVersion=5; Scope='windows-live-in-app-impairment'; Leg=$Leg }
    foreach ($name in $groups.Keys) {
        $role,$rows = $groups[$name]
        if ($rows -isnot [array]) { throw "$Leg missing typed projected group $name" }
        if (!$Origins[$role] -or $Origins[$role].Run -ne $Manifest.Run -or $Origins[$role].Session -ne $Manifest.Session -or
            $Origins[$role].Process -ne $Manifest.Processes[$role] -or $Origins[$role].Complete -isnot [bool] -or
            !$Origins[$role].Complete -or ($Origins[$role].Dropped -isnot [int] -and $Origins[$role].Dropped -isnot [long]) -or
            $Origins[$role].Dropped -ne 0) { throw "$Leg $role original source is incomplete or mismatched" }
        $stream = @{
            Source=$Manifest.Sources[$name]; Run=$Origins[$role].Run; Session=$Origins[$role].Session
            Role=$role; Process=$Origins[$role].Process; Complete=$Origins[$role].Complete; Dropped=$Origins[$role].Dropped; Rows=$rows
        }
        if ($role -ceq 'Authority') { $stream.AuthorityCapture = $Origins.Authority.Capture }
        $capture[$name] = $stream
    }
    $capture
}

function Get-EV47ProjectionInputs($Manifest, $References, $Bundle, [string]$Leg) {
    $profile = if ($Leg -ceq 'zero') { 'GameplayZero' } else { 'GameplayImpaired' }
    if ($Bundle.Profile -cne $profile -or $Bundle.Feature -cne 'gameplay-trial' -or
        $Bundle.ProtocolSchema -isnot [long] -and $Bundle.ProtocolSchema -isnot [int] -or $Bundle.ProtocolSchema -ne 3) {
        throw "$Leg is not the explicit development gameplay profile"
    }
    if (($Manifest.LauncherAnchor -isnot [int] -and $Manifest.LauncherAnchor -isnot [long]) -or
        $Manifest.LauncherAnchor -lt 1 -or $Manifest.LauncherAnchor -gt [long]::MaxValue-869 -or
        $Manifest.Anchor -ne $Manifest.LauncherAnchor+812 -or $Manifest.FinalTick -ne $Manifest.Anchor+57 -or
        $Bundle.SegmentAnchorTick -ne $Manifest.Anchor) { throw "$Leg RP17 segment or final tick differs" }
    foreach ($flag in 'NormalIdentitySetup','DeadlinesMet','TerminalComplete') {
        if ($Bundle.Launcher[$flag] -isnot [bool] -or !$Bundle.Launcher[$flag]) { throw "$Leg missing reviewed launcher $flag" }
    }
    foreach ($role in 'Authority','Worker','A','B') {
        $origin = $Bundle.Origins[$role]
        $digest = $Manifest.Originals[$role]
        if ($digest -cnotmatch '\A[0-9A-F]{64}\z' -or $origin.Sha256 -cne $digest -or
            $References.Originals[$role] -cne $digest -or
            $origin.Run -ne $Manifest.Run -or $origin.Session -ne $Manifest.Session -or
            $origin.Process -ne $Manifest.Processes[$role]) { throw "$Leg $role original identity or digest differs" }
    }
    $id = $Bundle.Identity
    if ($id.Run -ne $Manifest.Run -or $id.Session -ne $Manifest.Session -or
        $id.Host -ne $Manifest.Processes.Authority -or $id.Worker -ne $Manifest.Processes.Worker -or
        $Bundle.Origins.Authority.Capture -cne $Manifest.AuthorityCapture) { throw "$Leg original capture binding differs" }
    foreach ($role in 'A','B') {
        $client = $Bundle["Client$role"]
        if ($client.Process -ne $Manifest.Processes[$role] -or $client.Epoch -ne $Manifest.Epochs[$role] -or
            $client.Player -ne $Manifest.Players[$role] -or $client.Peer -ne $Manifest.Peers[$role]) {
            throw "$Leg client $role binding differs"
        }
    }
    $eligibility = @{}
    if ($Bundle.EligibilityByTarget -isnot [Collections.IDictionary] -or $Bundle.EligibilityByTarget.Count -ne 5) {
        throw "$Leg missing frozen eligibility"
    }
    foreach ($i in 0..4) {
        $target = [long]($Manifest.Anchor + 12 + $i)
        $eligible = $Bundle.EligibilityByTarget[[string]$target]
        if (($eligible -isnot [long] -and $eligible -isnot [int]) -or $eligible -ne $target-16) {
            throw "$Leg scripted eligibility differs at target $target"
        }
        $eligibility[$target] = $eligible
    }
    $callbackInventory = $References.HostInputCollected.Sequences
    if ($callbackInventory -isnot [array] -or !$callbackInventory.Count -or
        $References.Collected.CallbackLinks -isnot [Collections.IDictionary]) { throw "$Leg missing independent callback inventories" }
    foreach ($reference in $callbackInventory) {
        if (($reference -isnot [int] -and $reference -isnot [long]) -or $reference -le 0) {
            throw "$Leg invalid independent callback ordinal"
        }
    }
    @{
        Leg=$Leg; SegmentAnchorTick=$Manifest.Anchor; Identity=$id; AuthorityCapture=$Bundle.AuthorityCapture
        ClientA=$Bundle.ClientA; ClientB=$Bundle.ClientB; WorkerStreams=$Bundle.WorkerStreams
        CallbackInventory=$callbackInventory; EligibilityByTarget=$eligibility
    }
}

function Get-EV47TrialRows($Journal, [string]$Leg) {
    $source = @{}
    foreach ($row in $Journal) {
        if ($row.kind -cne 'gameplayTrial') { continue }
        $sequence = Read-QA9Id $row.sequence "$Leg trial source"
        if ($source.ContainsKey([string]$sequence) -or $row.leg -cne $Leg -or $row.action -cne 'right' -or
            ($row.eventKind -cin 'rawArrival','collected' -and $row.provenance -cne 'observed')) {
            throw "$Leg duplicate, mismatched or unavailable genuine trial source"
        }
        foreach ($key in 'formationRef','occurrenceRef','peer','player','epoch','inputSequence','targetTick') {
            $null = Read-QA9Id $row[$key] "$Leg actual trial $key"
        }
        $source[[string]$sequence] = $row
    }
    $source
}

function Add-EV47TrialSourceFields($Capture, $Original, [string]$Leg) {
    $map = [ordered]@{
        RawArrivals='rawArrival'; SourceSlots='sourceSlot'; RetryDispositions='retryDisposition'; Decisions='decision'
        Intake='scheduledRelease'; Queue='queued'; Collected='collected'; Dispositions='queueDisposition'
    }
    $previous = $null
    foreach ($name in $map.Keys) {
        $Capture[$name].Rows = @(foreach ($row in $Capture[$name].Rows) {
            $native = $Original[[string]$row.SourceSequence]
            if (!$native -or $native.eventKind -cne $map[$name] -or $native.event -ne $row.Event -or
                $native.player -ne $row.Player -or $native.epoch -ne $row.Epoch -or
                $native.inputSequence -ne $row.Sequence -or $native.targetTick -ne $row.Target -or
                ($row.Contains('Peer') -and $row.Peer -ne $native.peer)) {
                throw "$Leg $name differs from its exact original trial row"
            }
            if ($name -cnotin 'RawArrivals','RetryDispositions') {
                $raw = $Original[[string]$row.RawRef]
                if (!$raw -or $raw.arrivalKind -cne 'original' -or $raw.arrivalOrdinal -ne $native.originalArrivalOrdinal -or
                    $raw.formationRef -ne $native.formationRef -or $raw.occurrenceRef -ne $native.occurrenceRef) {
                    throw "$Leg $name lost the observed original formation or occurrence"
                }
            }
            $projected = @{}
            foreach ($key in $row.Keys) { $projected[$key] = $row[$key] }
            $projected.Peer = $native.peer
            if ($name -ceq 'Collected') {
                $order = Read-QA9Id $native.applicationOrder "$Leg actual application callback order"
                if ($native.callbackRef -ne $row.CallbackRef -or $native.applicationTick -ne $native.collectedTick -or
                    $native.collectedTick -ne $row.Tick -or $native.callbackRef -ge $native.sequence -or
                    (!$previous -and ($native.priorCallbackStatus -cne 'noneObserved' -or $null -ne $native.priorCallbackApplicationOrder)) -or
                    ($previous -and ($native.priorCallbackStatus -cne 'observed' -or
                        $native.priorCallbackApplicationOrder -ne $previous.applicationOrder -or $order -le $previous.applicationOrder))) {
                    throw "$Leg genuine application callback or prior occurrence differs"
                }
                $previous = $native
            }
            $projected
        })
    }
}

function Assert-EV47AppliedMotion($Capture, $Journal, $Witness, $Manifest, [string]$Leg) {
    Assert-QA9Row $Witness @{
        Run=$Manifest.Run; Session=$Manifest.Session; Process=$Manifest.Processes.Authority
        AuthorityCapture=$Manifest.AuthorityCapture; Complete=$true; Dropped=0
    } "$Leg independent applied motion"
    $outcomes = $Capture.Outcomes.Rows
    $effects = @($Journal | Where-Object {
        $_.kind -ceq 'appliedLaneInput' -and $_.tick -ge $Manifest.Anchor -and $_.tick -le $Manifest.FinalTick
    })
    if ($Witness.Sequences -isnot [array] -or $effects.Count -ne $outcomes.Count -or
        $Witness.Sequences.Count -ne $effects.Count) { throw "$Leg applied motion inventory differs" }
    $journalIndex = @{}
    foreach ($row in $Journal) {
        if ($row.kind -cin 'host_input_collected','laneCommit') { $journalIndex[[string]$row.sequence]=$row }
    }
    $eligible = [Collections.Generic.HashSet[long]]::new()
    foreach ($ordinal in $Witness.Sequences) {
        if (!$eligible.Add((Read-QA9Id $ordinal "$Leg independent applied motion ordinal"))) {
            throw "$Leg duplicate independently observed applied motion ordinal"
        }
    }
    $seen = [Collections.Generic.HashSet[long]]::new()
    $appliedRequests = [Collections.Generic.HashSet[long]]::new()
    foreach ($effect in $effects) {
        $id = Read-QA9Id $effect.sequence "$Leg actual applied motion ordinal"
        if (!$seen.Add($id) -or !$eligible.Contains($id)) { throw "$Leg applied motion ordinal was not independently observed" }
        # Distinct journal rows must consume distinct scored outcomes.
        if (!$appliedRequests.Add((Read-QA9Id $effect.requestId "$Leg applied request"))) {
            throw "$Leg repeated applied motion request"
        }
        $outcome = @($outcomes | Where-Object { $_.Tick -eq $effect.tick -and $_.Request -eq $effect.requestId })
        $selected = @($Capture.Dispositions.Rows | Where-Object {
            $_.Disposition -ceq 'selected' -and $_.Sequence -eq $effect.inputSequence -and $_.Target -eq $effect.tick
        })
        $native = $journalIndex[[string]$effect.collectedRef]
        $commit = $journalIndex[[string]$effect.commitRef]
        $confirmedCommit = @($Capture.Authority.Rows | Where-Object {
            $_.Tick -eq $effect.tick -and $_.Request -eq $effect.requestId -and $_.SourceSequence -eq $effect.commitRef
        })
        if ($outcome.Count -ne 1 -or $selected.Count -ne 1 -or $confirmedCommit.Count -ne 1 -or $selected[0].CallbackRef -ne $effect.collectedRef -or
            $outcome[0].Sequence -ne $effect.inputSequence -or $outcome[0].Epoch -ne $effect.epoch -or
            $native.kind -cne 'host_input_collected' -or $commit.kind -cne 'laneCommit' -or
            $native.sequence -ge $commit.sequence -or $commit.sequence -ge $id) {
            throw "$Leg applied motion lacks the exact selected callback and commit"
        }
        $ordinal = Read-QA9Id $native.collectOrdinal "$Leg native Collect ordinal"
        Assert-QA9Row $native @{
            peer=$selected[0].Peer; player=$selected[0].Player; epoch=$selected[0].Epoch
            inputSequence=$selected[0].Sequence; targetTick=$selected[0].Target; action='right'
        } "$Leg native Collect provenance"
        Assert-QA9Row $effect @{
            peer=$native.peer; player=$native.player; epoch=$native.epoch; inputSequence=$native.inputSequence
            targetTick=$native.targetTick; action='right'; collectOrdinal=$ordinal; tick=$commit.tick
            bodyId=$commit.snapshot.bodyId; requestId=$commit.requestId; beforeXMm=$commit.beforeXMm; afterXMm=$commit.afterXMm
        } "$Leg applied motion provenance"
        if ($commit.committedDirection -ne 1 -or $effect.afterXMm-$effect.beforeXMm -ne 10) {
            throw "$Leg applied motion lacks the committed signed displacement"
        }
    }
}

function Invoke-EV47GameplayComparison {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][Collections.IDictionary]$Paths,
        [Parameter(Mandatory)][Collections.IDictionary]$ReviewedSha256
    )

    $docs = @{}
    foreach ($key in 'Manifest','References','zero','impaired') {
        $docs[$key] = Read-EV47PinnedDocument $Paths[$key] $ReviewedSha256[$key] $key
    }
    $manifest = $docs.Manifest
    $references = $docs.References
    if ($manifest.Count -ne 2 -or $references.Count -ne 2) { throw 'Require both separately reviewed gameplay legs' }
    $inputs = @{}
    foreach ($leg in 'zero','impaired') {
        $inputs[$leg] = Get-EV47ProjectionInputs $manifest[$leg] $references[$leg] $docs[$leg] $leg
    }
    $rp21 = Join-Path $ev47Root '../trace-readback/reader.ps1'
    $qa20 = Join-Path $ev47Root '../checkpoints/compare.ps1'
    Assert-EV47CodePin $rp21 '53A29FAE9934EEF1D190A931A88C2E3348E4EC97E6A77483D825F503BA313F24'
    Assert-EV47CodePin $qa20 'DBD1A8D529B7B51982DA4D8AD00AA20536DFBD4A7FE7EE77AA9D17C6F46D3979'
    Assert-EV47CodePin (Join-Path $ev47Root '../checkpoints/expected.psd1') '9364788B80C15584C87D407D672F2D921604BB83F79DEEA120CC1BAE805BCA8A'
    . $rp21
    . $qa20
    $captures = @{}
    foreach ($leg in 'zero','impaired') {
        $argsForLeg = $inputs[$leg]
        $projection = Read-RP21GameplayLeg @argsForLeg
        $capture = ConvertTo-EV47Capture $projection $manifest[$leg] $docs[$leg].Origins $leg
        $journal = $argsForLeg.AuthorityCapture
        $original = Get-EV47TrialRows $journal $leg
        Add-EV47TrialSourceFields $capture $original $leg
        Assert-EV47AppliedMotion $capture $journal $references[$leg].AppliedMotion $manifest[$leg] $leg
        $captures[$leg] = $capture
    }
    Compare-QA9Gameplay -Manifest $manifest -Captures $captures -ObservedReferences $references
}
