# Public observations only. Existing owner supplies original capture coordinates and retained witnesses.
function Read-LiveContactDenialOriginalPlan($Selection,$AuthorityPath,$HostObservationRef,$WorkerProcess,$AnchorTick) {
    if (!(Test-ContactDenialScalarText $HostObservationRef) -or $WorkerProcess -isnot [long] -or
        $AnchorTick -isnot [long]) { throw 'Original Host source or planned base missing' }
    $row = Read-LiveTrialHostAnchor $AuthorityPath $Selection.Run $Selection.Session $Selection.HostProcess $WorkerProcess
    if (!$row) { throw 'No complete original Host commit' }
    $anchor = @{RunId=$Selection.RunId;HostObservationRef=$HostObservationRef;Run=$row.Run;Session=$row.Session
        HostProcess=$row.HostProcess;ObservedTick=$row.Tick;AnchorTick=$AnchorTick}
    $scenario = New-LiveContactDenialCallerPlan $Selection $anchor
    @{Scenario=$scenario;HostRow=$row;AuthorityPath=$AuthorityPath}
}

# PowerShell decodes an integral JSON number above Int64.MaxValue as BigInteger.
# Normalize only the public Connected values and matching Host remote ID.
function Convert-ContactDenialConnectedNumbers($Row) {
    $fields = switch -CaseSensitive ($Row.kind) {
        'gamePeerConnected' { 'elapsedNs','localId','localEntity' }
        'gamePlayerSlot' { 'remoteId' }
    }
    if (!$fields) { return $Row }
    $copy = [Collections.Specialized.OrderedDictionary]::new([StringComparer]::Ordinal)
    foreach ($key in $Row.Keys) { $copy.Add($key,$Row[$key]) }
    foreach ($field in $fields) {
        $value = $Row[$field]
        if ($value -is [System.Numerics.BigInteger]) {
            if ($value -lt [System.Numerics.BigInteger]::Zero -or
                $value -gt [System.Numerics.BigInteger][uint64]::MaxValue) {
                throw "Invalid original Connected $field."
            }
            $copy[$field] = [uint64]$value
        } elseif (!(Test-LivePublicGameIdentityNumber $value)) {
            throw "Invalid original Connected $field."
        }
    }
    return $copy
}

function Convert-ContactDenialRetainedConnectedRows($Events) {
    foreach ($event in $Events) {
        if ($event -isnot [Collections.IDictionary] -or $event.Row -isnot [Collections.IDictionary]) {
            throw 'Original Connected observation unavailable.'
        }
        $copy = [Collections.Specialized.OrderedDictionary]::new([StringComparer]::Ordinal)
        foreach ($key in $event.Keys) { $copy.Add($key,$event[$key]) }
        $copy.Row = Convert-ContactDenialConnectedNumbers $event.Row
        $copy
    }
}

function Read-ContactDenialOriginalRows($Path) {
    if (!(Test-ContactDenialScalarText $Path)) { throw 'Original public prefix path unavailable' }
    $lines = @(Read-LiveReplacementPrefix (Split-Path -Parent $Path) (Split-Path -Leaf $Path))
    if ($lines.Count -lt 2) { throw 'Original public prefix missing' }
    $header = ConvertFrom-LiveReplacementJson $lines[0]
    $rows = @(for ($i=1; $i -lt $lines.Count; $i++) {
        $row = ConvertFrom-LiveReplacementJson $lines[$i]
        if (!(Test-ContactDenialScalarText $row.kind) -or $row.kind -cin 'gap','end','authorityCapture','capture' -or
            !(Test-ContactDenialSlotInteger $row.sequence) -or $row.sequence -ne $i) {
            throw 'Original public prefix interrupted'
        }
        Convert-ContactDenialConnectedNumbers $row
    })
    @{Header=$header;Rows=$rows}
}

function Read-LiveContactDenialOriginalPassive($Binding,$OriginalA,$HostPrefix,$ClientPrefix) {
    $scenario=$Binding.Scenario
    $s=$scenario.Selection
    if ($OriginalA.Attempt -isnot [int] -and $OriginalA.Attempt -isnot [long]) { throw 'Original attempt unavailable' }
    if (!(Test-ContactDenialScalarText $OriginalA.Participant) -or $OriginalA.Participant -cne 'A:1' -or $OriginalA.Attempt -ne 1 -or
        !(Test-ContactDenialScalarText $HostPrefix.Path) -or !(Test-ContactDenialScalarText $Binding.AuthorityPath) -or
        !(Test-ContactDenialScalarText $HostPrefix.CaptureRef) -or !(Test-ContactDenialScalarText $ClientPrefix.CaptureRef) -or
        !(Test-ContactDenialScalarText $scenario.Anchor.HostObservationRef) -or
        !(Test-ContactDenialScalarText $OriginalA.ClientCaptureRef) -or
        $HostPrefix.Path -cne $Binding.AuthorityPath -or
        $HostPrefix.CaptureRef -cne $scenario.Anchor.HostObservationRef -or
        $ClientPrefix.CaptureRef -cne $OriginalA.ClientCaptureRef -or
        $HostPrefix.CaptureRef -ieq $ClientPrefix.CaptureRef) { throw 'Original capture linkage differs' }
    $exact = Read-LiveTrialHostAnchor $Binding.AuthorityPath $s.Run $s.Session $s.HostProcess $Binding.HostRow.WorkerProcess $Binding.HostRow
    if (!$exact -or $exact.Tick -ne $scenario.Plan.ObservedTick) { throw 'Retained Host anchor differs' }
    # Registration is independently retained. Never construct its references from the comparison below.
    $retainedPeers=@(Convert-ContactDenialRetainedConnectedRows $ClientPrefix.Events)
    $retainedSlots=@(Convert-ContactDenialRetainedConnectedRows $HostPrefix.Slots)
    $registration=Get-LiveContactDenialObservedRegistration $OriginalA $ClientPrefix.Header $retainedPeers $HostPrefix.Header $retainedSlots
    $client=Read-ContactDenialOriginalRows $ClientPrefix.Path
    $authority=Read-ContactDenialOriginalRows $Binding.AuthorityPath
    $slots=@($authority.Rows | Where-Object kind -CEQ gamePlayerSlot)
    $peers=@($client.Rows | Where-Object { $_.kind -cin 'gamePeerConnected','gamePeerAmbiguous' })
    if ($slots.Count -ne 1 -or $HostPrefix.Slots.Count -ne 1 -or $HostPrefix.Slots[0].Row.slot -ne $slots[0].slot -or $slots[0].sequence -le $exact.SourceSequence -or
        !(Test-ContactDenialScalarText $HostPrefix.SlotRef) -or $HostPrefix.SlotRef -cne $registration.SlotWitnessRef) {
        throw 'Original A slot prefix differs'
    }
    $observed=@{Header=$client.Header;CaptureRef=$ClientPrefix.CaptureRef;ConnectedRef=$ClientPrefix.ConnectedRef;PeerRows=$peers}
    $prefix=@{Header=$authority.Header;SlotFacts=$slots;Registration=$registration;Client=$observed}
    Get-LiveContactDenialCallerPassiveB $scenario $prefix
}

# The selection data is supplied by the original supervised owner. Resolving
# these bytes and binding the original setup carries no activation authority.
function Initialize-LiveContactDenialPublicMode($Context, $Digest, $VectorBytes, $Original) {
    $selection=Resolve-LiveContactDenialFixture $Digest $VectorBytes $Context $Original
    $Context.ContactDenialStartupData=New-LiveContactDenialStartupData $Context $selection
    $selection
}

# Only invoked at the original observation boundaries by their existing owner.
function Set-LiveContactDenialPublicHostPlan($Context, $HostObservation) {
    $data=$Context.ContactDenialStartupData
    if ($data -isnot [Collections.IDictionary] -or $data.Scenario -or
        $HostObservation -isnot [Collections.IDictionary]) {
        throw 'ContactDenial requires the original Host observation before allocating A.'
    }
    $binding=Read-LiveContactDenialOriginalPlan $data.Selection $HostObservation.AuthorityPath $HostObservation.HostObservationRef $HostObservation.WorkerProcess $HostObservation.AnchorTick
    # Keep the original in-memory binding and a detached typed snapshot of its
    # complete selection, plan, script, and exact retained Host row coordinates.
    $snapshot=[Management.Automation.PSSerializer]::Serialize($binding,12)
    Set-LiveContactDenialOriginalScenario $Context $binding.Scenario
    $data.PublicHostBinding=@{Original=$binding;Snapshot=$snapshot}
    $binding
}

function Set-LiveContactDenialPublicOriginalA($Context, $Binding, $OriginalA, $HostPrefix, $ClientPrefix) {
    $data=$Context.ContactDenialStartupData
    if ($data -isnot [Collections.IDictionary] -or !$data.Scenario -or $Context.Contains('ContactDenialOriginalA') -or
        $data.PublicHostBinding -isnot [Collections.IDictionary] -or
        ![object]::ReferenceEquals($Binding,$data.PublicHostBinding.Original) -or
        [Management.Automation.PSSerializer]::Serialize($Binding,12) -cne $data.PublicHostBinding.Snapshot -or
        !(Test-ContactDenialScalarText $data.ScriptSha256) -or
        $Binding.Scenario.Plan.ClientA.Sha256 -cne $data.ScriptSha256 -or
        !(Test-ContactDenialScalarText $data.Scenario.Anchor.HostObservationRef) -or
        $Binding.Scenario.Anchor.HostObservationRef -cne $data.Scenario.Anchor.HostObservationRef) {
        throw 'ContactDenial requires the original bound A plan exactly once.'
    }
    $early=Read-LiveContactDenialOriginalPassive $Binding $OriginalA $HostPrefix $ClientPrefix
    $snapshot=[Management.Automation.PSSerializer]::Serialize($early,12)
    $Context.ContactDenialOriginalA=$early.OriginalA
    $data.PublicEarlyBinding=@{Original=$early;Snapshot=$snapshot}
    $early
}

function Complete-LiveContactDenialPublicReadbacks($Context, $Binding, $Early, $Closed, $AReadback, $BReadback) {
    $data=$Context.ContactDenialStartupData
    if ($data -isnot [Collections.IDictionary] -or
        $data.PublicHostBinding -isnot [Collections.IDictionary] -or $data.PublicEarlyBinding -isnot [Collections.IDictionary] -or
        ![object]::ReferenceEquals($Binding,$data.PublicHostBinding.Original) -or
        ![object]::ReferenceEquals($Early,$data.PublicEarlyBinding.Original) -or
        ![object]::ReferenceEquals($Early.OriginalA,$Context.ContactDenialOriginalA) -or
        [Management.Automation.PSSerializer]::Serialize($Binding,12) -cne $data.PublicHostBinding.Snapshot -or
        [Management.Automation.PSSerializer]::Serialize($Early,12) -cne $data.PublicEarlyBinding.Snapshot) {
        throw 'ContactDenial readbacks require the retained original Host and A bindings.'
    }
    Complete-LiveContactDenialCaller $Binding.Scenario $Early $Closed $AReadback $BReadback
}
