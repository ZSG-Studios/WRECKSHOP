# In-memory CL60 public fields after teardown. No capture or custody decisions.
. "$PSScriptRoot/encounter.ps1"
function Compare-ContactPresenterRuns {
    param($A,$B,$WindowsInstance,[Collections.IDictionary]$Lifetime,[Collections.IDictionary]$Inputs)
    function Require-Fields($Object,$Fields) {
        if ($Object -isnot [Collections.IDictionary] -or $Object.Count -ne $Fields.Count) {
            throw 'Incomplete or unexpected presenter fields.'
        }
        foreach ($key in $Fields.Keys) {
            if ($key -cnotin $Object.Keys -or ($Fields[$key] -and $Object[$key] -isnot $Fields[$key])) {
                throw "Missing or mistyped presenter field: $key"
            }
        }
    }
    function Join-Sample($Refs,$Kind,$Counter,$ProcessId,$Epoch,$Frequency) {
        Require-Fields $Refs @{DomainRef=[string];StreamRef=[string];SampleRef=[string];RecordRef=[string];Line=[long]}
        Require-Fields $Counter @{raw=[long];lower=[long];upper=[long]}
        @{} + $Refs + @{Kind=$Kind;Process=$ProcessId;Epoch=$Epoch;Frequency=$Frequency
            Raw=$Counter.raw;Lower=$Counter.lower;Upper=$Counter.upper}
    }
    $runs=@{A=$A;B=$B}
    $issues=foreach ($role in 'A','B') {
        $run=$runs[$role]
        if ($run.result -is [Collections.IDictionary] -and 'Err' -cin $run.result.Keys) {
            "$role run failed: $($run.result.Err)"
        } elseif ($run.result -isnot [Collections.IDictionary] -or $run.result.Count -ne 1 -or
            'Ok' -cnotin $run.result.Keys -or $null -ne $run.result.Ok) { "$role run result unavailable" }
        if ($null -eq $run.receipt) { "$role capture unavailable" }
    }
    if ($issues) { throw ($issues -join ' / ') }
    $children=$Lifetime.Children
    if ($children -isnot [Collections.IDictionary] -or $children.Count -ne 3) {
        throw 'Missing original presenter lifetime children.'
    }
    $captures=@{Host=$Inputs.Binding.HostProcess;'A:1'=$Inputs.Binding.Roles.A.Process;'B:1'=$Inputs.Binding.Roles.B.Process}
    $sources=@{Host=$Inputs.Anchor.HostObservationRef;'A:1'=$Inputs.Evidence.OriginalLines.A.SourceRef;'B:1'=$Inputs.Evidence.OriginalLines.B.SourceRef}
    $pids=[Collections.Generic.HashSet[uint32]]::new()
    $ids=[Collections.Generic.HashSet[long]]::new()
    $instances=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($participant in 'Host','A:1','B:1') {
        $child=$children[$participant]
        if ($child -isnot [Collections.IDictionary] -or $child.Participant -isnot [string] -or
            $child.Participant -cne $participant -or $child.NativePid -isnot [uint32] -or
            !$child.NativePid -or !$pids.Add($child.NativePid) -or $child.Process -isnot [long] -or
            $child.Process -le 0 -or !$ids.Add($child.Process) -or $captures[$participant] -isnot [long] -or
            $child.Process -ne $captures[$participant] -or $child.IncarnationRef -isnot [string] -or
            [string]::IsNullOrWhiteSpace($child.IncarnationRef) -or !$instances.Add($child.IncarnationRef) -or
            $child.CaptureRef -isnot [string] -or [string]::IsNullOrWhiteSpace($child.CaptureRef) -or
            $sources[$participant] -isnot [string] -or $child.CaptureRef -cne $sources[$participant]) {
            throw "Original presenter child differs: $participant"
        }
    }
    $copy=@{}+$Inputs
    $copy.Evidence=@{}+$Inputs.Evidence
    $q=@{}+$Inputs.Evidence.QpcOrder
    $copy.Evidence.QpcOrder=$q
    Require-Fields $q @{Domain=[Collections.IDictionary];A=[Collections.IDictionary];B=[Collections.IDictionary]}
    foreach ($role in 'A','B') {
        Require-Fields $runs[$role] @{result=[Collections.IDictionary];receipt=[Collections.IDictionary]}
        $p=$runs[$role].receipt
        Require-Fields $p @{binding=[Collections.IDictionary];frequency=[long];baseline=[Collections.IDictionary]
            first_offer=$null;additional_baselines=[uint64]}
        $id=$p.binding
        Require-Fields $id @{run=[uint64];session=[uint64];windows_instance=[uint64];host_process=[uint32]
            client_process=[uint32];role=[string];attempt=[uint32];script_sha256=$null}
        if ($WindowsInstance -isnot [uint64] -or !$WindowsInstance -or $id.windows_instance -ne $WindowsInstance -or
            $id.run -ne $Inputs.Binding.Run -or $id.session -ne $Inputs.Binding.Session -or
            $id.host_process -ne $children.Host.NativePid -or $id.role -cne $role -or $id.attempt -ne 1) {
            throw "Original presenter binding differs: $role"
        }
        $original=$children["${role}:1"]
        if ($id.client_process -ne $original.NativePid) { throw "Unavailable original slot or stream binding: $role" }
        $base=$p.baseline
        Require-Fields $base @{epoch=[uint64];state=[Collections.IDictionary];view_installed=[bool];counter=[Collections.IDictionary]}
        $state=$base.state
        Require-Fields $state @{tick=[uint64];body_id=[uint64];position_mm=[int[]];owner=$null;revision=[uint64];contacts=[uint32]}
        $row=$Inputs.Clients[$role].Rows[0]
        if ($null -ne $state.owner -and $state.owner -isnot [uint64]) { throw 'Invalid presenter owner.' }
        $owner=if ($null -ne $state.owner) { [string]$state.owner }
        if ($row.kind -cne 'client_observation' -or $row.baseline -isnot [bool] -or !$row.baseline -or
            $row.epoch -ne $base.epoch -or $row.tick -ne $state.tick -or $row.bodyId -cne [string]$state.body_id -or
            $row.positionMm.Count -ne 3 -or $state.position_mm.Length -ne 3 -or
            $row.revision -isnot [long] -or $row.contacts -isnot [long] -or
            ($null -ne $row.owner -and $row.owner -isnot [string]) -or
            'owner' -cnotin $row.Keys -or $row.owner -cne $owner -or
            $row.revision -ne $state.revision -or $row.contacts -ne $state.contacts) {
            throw "Original physical baseline differs: $role"
        }
        foreach ($i in 0..2) {
            if ($row.positionMm[$i] -isnot [int] -or $row.positionMm[$i] -ne $state.position_mm[$i]) { throw "Original physical position differs: $role" }
        }
        $refs=$q[$role]
        $fields=@{SlotReviewRef=[string];SlotWitnessRef=[string];Slot=[long];Player=[long];Participant=[string]
            StreamRef=[string];Complete=[bool];Lost=[long];ObservedInputCount=[long];Baseline=[Collections.IDictionary]}
        if ($role -ceq 'A') { $fields.FirstOffer=[Collections.IDictionary] }
        Require-Fields $refs $fields
        $card=@{}+$refs+@{Process=$original.Process;Epoch=[long]$base.epoch
            AdditionalBaselines=[long]$p.additional_baselines;FirstOfferCount=[long]($null -ne $p.first_offer)}
        $q[$role]=$card
        $sample=Join-Sample $refs.Baseline PostBaseline $base.counter $card.Process $card.Epoch $p.frequency
        $card.Baseline=$sample+@{ViewInstalled=$base.view_installed;Tick=[long]$state.tick;BodyId=[string]$state.body_id}
        if ($role -ceq 'B') {
            if ($null -ne $id.script_sha256 -or $null -ne $p.first_offer) { throw 'Unexpected B script or offer.' }
            continue
        }
        $offer=$p.first_offer
        Require-Fields $offer @{after_tick=[uint64];confirmed_tick=[uint64];intent=[Collections.IDictionary]
            counter=[Collections.IDictionary];writer_returned=[bool]}
        $intent=$offer.intent
        Require-Fields $intent @{epoch=[uint64];sequence=[uint64];target_tick=[uint64];action=[string]}
        if ($intent.action -cne 'Take' -or $id.script_sha256 -isnot [byte[]] -or $id.script_sha256.Length -ne 32) {
            throw 'Missing original Take or script digest.'
        }
        $sample=Join-Sample $refs.FirstOffer PreOffer $offer.counter $card.Process ([long]$intent.epoch) $p.frequency
        $card.FirstOffer=$sample+@{AfterTick=[long]$offer.after_tick;ConfirmedTick=[long]$offer.confirmed_tick
            Sequence=[long]$intent.sequence;TargetTick=[long]$intent.target_tick;Action='take'
            WriterReturned=$offer.writer_returned;ScriptSha256=[Convert]::ToHexString($id.script_sha256)}
    }
    Compare-LiveContactDenialEncounter @copy
}
