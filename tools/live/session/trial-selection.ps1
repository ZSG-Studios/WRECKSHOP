#Requires -Version 7.2

function Assert-TrialSelectionFields($Value, [string[]] $Fields, [string] $Name) {
    if ($Value -isnot [Collections.IDictionary] -or $Value.Count -ne $Fields.Count) {
        throw "Invalid $Name shape"
    }
    foreach ($key in $Value.Keys) {
        if ($key -isnot [string] -or $key -cnotin $Fields) { throw "Invalid $Name field" }
    }
}

function ConvertTo-TrialSelectionInteger($Value, [string] $Name) {
    if (($Value -isnot [int] -and $Value -isnot [long] -and
        $Value -isnot [uint32] -and $Value -isnot [uint64]) -or $Value -le 0) {
        throw "Invalid positive integer: $Name"
    }
    [uint64]$Value
}

function Copy-TrialSelectionSource($Value) {
    $fields = @('Run','Session','HostProcess','WorkerProcess','Tick','SourceSequence')
    Assert-TrialSelectionFields $Value $fields 'native source'
    $source = [ordered]@{}
    foreach ($field in $fields) { $source[$field] = ConvertTo-TrialSelectionInteger $Value[$field] $field }
    if ($source.HostProcess -eq $source.WorkerProcess) { throw 'Host and worker identities alias' }
    $source
}

function Assert-TrialSelectionSourceMatch($Authored, $Observed) {
    foreach ($key in $Authored.Keys) {
        if ($Authored[$key] -ne $Observed[$key]) { throw "Native source differs: $key" }
    }
}

function Copy-TrialSelectionProposal($Value) {
    Assert-TrialSelectionFields $Value @('Mode','Source','AnchorTick','SegmentTick','FinalTick') 'proposal'
    if ($Value.Mode -isnot [string] -or $Value.Mode -cnotin 'GameplayZero','GameplayImpaired') {
        throw 'Invalid explicit trial mode'
    }
    $proposal = [ordered]@{ Mode=$Value.Mode; Source=(Copy-TrialSelectionSource $Value.Source) }
    foreach ($field in 'AnchorTick','SegmentTick','FinalTick') {
        $proposal[$field] = ConvertTo-TrialSelectionInteger $Value[$field] $field
    }
    if ([decimal]$proposal.AnchorTick + 812 -ne [decimal]$proposal.SegmentTick -or
        [decimal]$proposal.SegmentTick + 57 -ne [decimal]$proposal.FinalTick) { throw 'Trial tick window differs' }
    $proposal
}

function New-TrialSelectionReadOnlyRecord([Collections.IDictionary] $Fields) {
    $record = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($key in $Fields.Keys) { $record.Add($key,$Fields[$key]) }
    [Collections.ObjectModel.ReadOnlyDictionary[string,object]]::new($record)
}

function Get-TrialSelectionPlanParts($RetainedPlan, $RetainedFact, $IncompatibleSha256) {
    if ($RetainedPlan.Runnable -isnot [bool] -or $RetainedPlan.Runnable) { throw 'Require the held retained trial data plan' }
    $plan = Copy-TrialSelectionProposal $RetainedPlan.Proposal
    Assert-TrialSelectionFields $RetainedFact @('Run','Session','HostProcess','WorkerProcess','Tick',
        'SourceSequence','SourceByteOffset','SourceByteLength') 'retained fact'
    $source = [ordered]@{}
    foreach ($key in $plan.Source.Keys) { $source[$key] = $RetainedFact[$key] }
    $source = Copy-TrialSelectionSource $source
    Assert-TrialSelectionSourceMatch $plan.Source $source
    $offset = ConvertTo-TrialSelectionInteger $RetainedFact.SourceByteOffset 'SourceByteOffset'
    $length = ConvertTo-TrialSelectionInteger $RetainedFact.SourceByteLength 'SourceByteLength'
    if ($offset -ne (ConvertTo-TrialSelectionInteger $RetainedPlan.NativeRowLocator.SourceByteOffset 'planned byte offset') -or
        $length -ne (ConvertTo-TrialSelectionInteger $RetainedPlan.NativeRowLocator.SourceByteLength 'planned byte length') -or
        $length -gt 8192) { throw 'Native locator differs' }
    $lead = ConvertTo-TrialSelectionInteger $RetainedPlan.MinimumAnchorLeadTicks 'minimum anchor lead'
    if ($lead -ne 2700 -or [decimal]$source.Tick + [decimal]$lead -ne [decimal]$plan.AnchorTick) {
        throw 'Original anchor lead differs'
    }

    $trial = $RetainedPlan.TrialPlan
    $roles = $trial.RoleInputs
    $leg = if ($plan.Mode -ceq 'GameplayZero') { 'Zero' } else { 'Impaired' }
    if ($trial.Mode -cne $plan.Mode -or $trial.Feature -cne 'gameplay-trial' -or
        (ConvertTo-TrialSelectionInteger $trial.ProjectSchema 'project schema') -ne 3 -or
        (ConvertTo-TrialSelectionInteger $trial.SegmentTick 'trial segment') -ne $plan.SegmentTick -or
        (ConvertTo-TrialSelectionInteger $trial.FinalTick 'trial final tick') -ne $plan.FinalTick) {
        throw 'Retained trial trial identity differs'
    }
    Assert-TrialSelectionFields $roles @('Host','A','B') 'roles'
    foreach ($name in 'Host','A','B') {
        $role = $roles[$name]
        if ($role.Role -cne $name -or (ConvertTo-TrialSelectionInteger $role.Attempt 'attempt') -ne 1 -or
            $role.ApplicationLeg -cne $leg -or (ConvertTo-TrialSelectionInteger $role.SegmentTick 'role segment') -ne $plan.SegmentTick) {
            throw "Retained trial role differs: $name"
        }
    }
    if ($roles.A.Participant -cne 'A:1' -or $roles.B.Participant -cne 'B:1' -or
        $roles.A.ImageSha256 -cne $roles.B.ImageSha256 -or $null -ne $roles.B.Input -or
        $roles.A.Input.Bytes -isnot [byte[]] -or !$roles.A.Input.Bytes.Length) { throw 'Retained trial client role or script differs' }
    $scriptHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($roles.A.Input.Bytes))
    if ($scriptHash -cne $roles.A.Input.Sha256) { throw 'Retained trial authored script bytes differ' }
    $pins = [ordered]@{
        Stage=$trial.StageManifestSha256; Host=$roles.Host.ImageSha256; Client=$roles.A.ImageSha256
        Incompatible=$IncompatibleSha256; Worker=$roles.Host.WorkerSha256; Script=$scriptHash
    }
    foreach ($key in $pins.Keys) {
        if ($pins[$key] -isnot [string] -or $pins[$key] -cnotmatch '\A[0-9A-F]{64}\z') {
            throw "Missing reviewed digest: $key"
        }
    }
    if ($pins.Incompatible -ceq $pins.Client) { throw 'Ordinary selected and mismatch client digests alias' }
    @{ Proposal=$plan; RetainedSource=$source; ByteOffset=$offset; ByteLength=$length; Lead=$lead; Pins=$pins }
}

function Assert-TrialSelectionProposalMatch($Planned, $Bound) {
    if ($Bound.Mode -cne $Planned.Mode) { throw 'Bound trial mode differs' }
    foreach ($field in 'AnchorTick','SegmentTick','FinalTick') {
        if ($Bound[$field] -ne $Planned[$field]) { throw "Bound trial window differs: $field" }
    }
    Assert-TrialSelectionSourceMatch $Planned.Source $Bound.Source
}

function ConvertTo-TrialSelectionNativeSource($Source) {
    New-TrialSelectionReadOnlyRecord @{
        run=$Source.Run; session=$Source.Session; host_process=$Source.HostProcess
        worker_process=$Source.WorkerProcess; tick=$Source.Tick; source_sequence=$Source.SourceSequence
    }
}

function ConvertFrom-TrialSelectionNativeSource($Source) {
    Assert-TrialSelectionFields $Source @('run','session','host_process','worker_process','tick','source_sequence') 'native source'
    Copy-TrialSelectionSource @{
        Run=$Source.run; Session=$Source.session; HostProcess=$Source.host_process
        WorkerProcess=$Source.worker_process; Tick=$Source.tick; SourceSequence=$Source.source_sequence
    }
}

function Read-TrialSelectionNativeProposal($Value) {
    Assert-TrialSelectionFields $Value @('mode','source','anchor_tick','segment_tick','final_tick') 'native proposal'
    if ($Value.mode -isnot [string]) { throw 'Invalid explicit trial mode' }
    $mode = switch -CaseSensitive ($Value.mode) {
        'Zero' { 'GameplayZero' }
        'Impaired' { 'GameplayImpaired' }
        default { throw 'Invalid explicit trial mode' }
    }
    Copy-TrialSelectionProposal @{
        Mode=$mode; Source=(ConvertFrom-TrialSelectionNativeSource $Value.source)
        AnchorTick=$Value.anchor_tick; SegmentTick=$Value.segment_tick; FinalTick=$Value.final_tick
    }
}

function New-LiveTrialSelectionRecord($RetainedPlan, $RetainedFact, [string] $ReviewedIncompatibleSha256) {
    $parts = Get-TrialSelectionPlanParts $RetainedPlan $RetainedFact $ReviewedIncompatibleSha256
    $plan = $parts.Proposal
    $mode = if ($plan.Mode -ceq 'GameplayZero') { 'Zero' } else { 'Impaired' }
    $scope = [ordered]@{
        identity=(New-TrialSelectionReadOnlyRecord @{
            run=$parts.RetainedSource.Run; session=$parts.RetainedSource.Session
            host_process=$parts.RetainedSource.HostProcess; worker_process=$parts.RetainedSource.WorkerProcess
        })
        project_schema=[uint32]3; passive_b=$true
    }
    $digests = [ordered]@{
        stage_sha256='Stage'; host_sha256='Host'; client_sha256='Client'
        incompatible_sha256='Incompatible'; worker_sha256='Worker'; script_a_sha256='Script'
    }
    foreach ($key in $digests.Keys) {
        $hex = $parts.Pins[$digests[$key]]
        if ($hex -cmatch '\A0{64}\z') { throw "Missing reviewed digest: $key" }
        $scope[$key] = [Array]::AsReadOnly([Convert]::FromHexString($hex))
    }
    New-TrialSelectionReadOnlyRecord @{
        schema=[uint32]1; scope=(New-TrialSelectionReadOnlyRecord $scope)
        proposal=(New-TrialSelectionReadOnlyRecord @{
            mode=$mode; source=(ConvertTo-TrialSelectionNativeSource $plan.Source)
            anchor_tick=$plan.AnchorTick; segment_tick=$plan.SegmentTick; final_tick=$plan.FinalTick
        })
        retained=(New-TrialSelectionReadOnlyRecord @{
            source=(ConvertTo-TrialSelectionNativeSource $parts.RetainedSource)
            byte_offset=$parts.ByteOffset; byte_length=$parts.ByteLength
        })
        minimum_lead=$parts.Lead
    }
}

function Confirm-LiveTrialSelectionResult($AuthoredSelection, $ObservedReceipt) {
    if ($AuthoredSelection -isnot [Collections.IDictionary] -or !$AuthoredSelection.IsReadOnly) {
        throw 'Require the immutable authored selection'
    }
    if ($null -eq $ObservedReceipt) { throw 'Actual Host result unavailable' }
    Assert-TrialSelectionFields $ObservedReceipt @('schema','scope','value') 'Host receipt'
    if ((ConvertTo-TrialSelectionInteger $ObservedReceipt.schema 'receipt schema') -ne 1) {
        throw 'Host receipt schema differs'
    }
    $expected = $AuthoredSelection.scope
    $observed = $ObservedReceipt.scope
    Assert-TrialSelectionFields $observed @($expected.Keys) 'Host receipt scope'
    Assert-TrialSelectionFields $observed.identity @($expected.identity.Keys) 'Host receipt identity'
    foreach ($key in $expected.identity.Keys) {
        if ((ConvertTo-TrialSelectionInteger $observed.identity[$key] $key) -ne $expected.identity[$key]) {
            throw "Host receipt identity differs: $key"
        }
    }
    if ((ConvertTo-TrialSelectionInteger $observed.project_schema 'receipt project schema') -ne $expected.project_schema -or
        $observed.passive_b -isnot [bool] -or !$observed.passive_b) { throw 'Host receipt role scope differs' }
    foreach ($key in $expected.Keys | Where-Object { $_.EndsWith('_sha256',[StringComparison]::Ordinal) }) {
        $bytes = $observed[$key]
        if ($bytes -isnot [Collections.IList] -or $bytes.Count -ne 32) { throw "Host receipt digest differs: $key" }
        for ($i=0; $i -lt 32; $i++) {
            if ($bytes[$i] -isnot [byte] -or $bytes[$i] -ne $expected[$key][$i]) { throw "Host receipt digest differs: $key" }
        }
    }
    $value = $ObservedReceipt.value
    if ($value -isnot [Collections.IDictionary] -or $value.kind -isnot [string]) { throw 'Invalid Host result shape' }
    switch -CaseSensitive ($value.kind) {
        'HostRefused' { Assert-TrialSelectionFields $value @('kind') 'Host refusal'; throw 'Host refused selection' }
        'BindingMismatch' { Assert-TrialSelectionFields $value @('kind') 'Host refusal'; throw 'Host reported binding mismatch' }
        'Accepted' { Assert-TrialSelectionFields $value @('kind','proposal') 'Host Bound result' }
        default { throw 'Invalid Host result kind' }
    }
    $bound = Read-TrialSelectionNativeProposal $value.proposal
    $planned = Read-TrialSelectionNativeProposal $AuthoredSelection.proposal
    Assert-TrialSelectionProposalMatch $planned $bound
    Assert-TrialSelectionSourceMatch (ConvertFrom-TrialSelectionNativeSource $AuthoredSelection.retained.source) $bound.Source
    # Freeze the observed values so later caller mutation cannot change the result.
    New-TrialSelectionReadOnlyRecord @{
        mode=$value.proposal.mode; source=(ConvertTo-TrialSelectionNativeSource $bound.Source)
        anchor_tick=$bound.AnchorTick; segment_tick=$bound.SegmentTick; final_tick=$bound.FinalTick
    }
}
