#Requires -Version 7.2
. "$PSScriptRoot/input.ps1"

function New-LiveContactDenialInputPlan([System.Collections.IDictionary] $Anchor) {
    if ($Anchor.RunId -isnot [string] -or !$Anchor.RunId -or
        $Anchor.HostObservationRef -isnot [string] -or !$Anchor.HostObservationRef -or
        $Anchor.ObservedTick -isnot [long] -or $Anchor.ObservedTick -lt 1 -or
        $Anchor.AnchorTick -isnot [long] -or $Anchor.AnchorTick -lt $Anchor.ObservedTick) {
        throw 'Missing original authority anchor evidence.'
    }

    $path = Join-Path $PSScriptRoot '../../tests/multiplayer/contact-denial/expected.psd1'
    if ((Get-FileHash -LiteralPath $path).Hash -cne '2C32DB2D3B2A470E2C0C2B80F50B1FE94730DC5F424DB4ECC7E69ADF902A6C10') {
        throw 'Contact-denial vector differs from the reviewed input.'
    }
    $vector = Import-PowerShellDataFile -LiteralPath $path
    if ($Anchor.AnchorTick - $Anchor.ObservedTick -lt $vector.MinimumAnchorLeadTicks) {
        throw 'Contact-denial anchor must retain its 300-tick minimum lead.'
    }

    $anchorTick = $Anchor.AnchorTick
    $finalTick = Get-LiveScenarioTick $anchorTick $vector.FinalOffset
    $rows = @(Get-LiveScenarioInput $vector 'A:1' $anchorTick)
    $firstOffer = Get-LiveScenarioTick $anchorTick ($vector.Scripts['A:1'][0].Tick - $vector.InputLeadTicks)
    $bytes = [Text.Encoding]::ASCII.GetBytes(($rows -join [char]10) + [char]10)
    [pscustomobject]@{
        RunId=$Anchor.RunId; HostObservationRef=$Anchor.HostObservationRef
        AnchorTick=$anchorTick; ObservedTick=$Anchor.ObservedTick
        TickRateHz=$vector.TickRateHz; InputLeadTicks=$vector.InputLeadTicks
        FirstOfferTick=$firstOffer; FirstAuthorityTick=(Get-LiveScenarioTick $anchorTick $vector.Physical[0].From)
        FinalAuthorityTick=$finalTick
        ClientA=[pscustomobject]@{
            Participant='A:1'; FileName='contact-denial-A.txt'; Bytes=$bytes
            Sha256=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
        }
        ClientB=[pscustomobject]@{ Participant='B:1'; FileName=$null; Bytes=$null; Sha256=$null }
    }
}

# The caller supplies independent original baseline records and exactly one observed
# A script binding. This checks correspondence only, with no launch or policy decision.
function Assert-LiveContactDenialInputs(
    [System.Collections.IDictionary] $Anchor, [object[]] $Baselines, [object[]] $Scripts
) {
    $plan = New-LiveContactDenialInputPlan $Anchor
    if ($Baselines.Count -ne 2) { throw 'Expected original A:1 and B:1 baselines.' }
    $refs = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $processes = [Collections.Generic.HashSet[long]]::new()
    $body = $null
    foreach ($role in 'A:1','B:1') {
        $matching = @($Baselines | Where-Object { $_.Participant -is [string] -and $_.Participant -ceq $role })
        if ($matching.Count -ne 1) { throw "Expected one original baseline for $role." }
        $row = $matching[0]
        if ($row.RunId -isnot [string] -or $row.RunId -cne $plan.RunId -or
            $row.Original -isnot [bool] -or !$row.Original -or $row.Eligible -isnot [bool] -or !$row.Eligible -or
            $row.Process -isnot [long] -or $row.Process -le 0 -or !$processes.Add($row.Process) -or
            $row.SourceRef -isnot [string] -or !$row.SourceRef -or !$refs.Add($row.SourceRef) -or
            $row.BodyId -isnot [string] -or !$row.BodyId -or ($body -and $row.BodyId -cne $body)) {
            throw "Missing eligible same-run original baseline for $role."
        }
        $body = $row.BodyId
        if ($row.Tick -isnot [long] -or $row.Tick -lt 1 -or $row.Tick -gt $plan.FirstOfferTick) {
            throw "Baseline is unavailable by first eligibility for $role."
        }
    }
    if ($Scripts.Count -ne 1 -or $Scripts[0].Participant -isnot [string] -or
        $Scripts[0].Participant -cne 'A:1' -or $Scripts[0].Sha256 -isnot [string] -or
        $Scripts[0].Sha256 -cne $plan.ClientA.Sha256 -or $Scripts[0].Bytes -isnot [byte[]] -or
        [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Scripts[0].Bytes)) -cne $plan.ClientA.Sha256) {
        throw 'Expected exactly one matching A:1 script and passive B:1.'
    }
    $plan
}

# Data only. The existing supervised owner authenticates the original selection,
# their release, slot review, and Windows domain. A reference never grants approval.
function New-LiveContactDenialScenario($Selection, $Anchor) {
    if ($Selection -isnot [Collections.IDictionary] -or !(Test-ContactDenialScalarText $Selection.Mode) -or
        !(Test-ContactDenialScalarText $Selection.Addon) -or !(Test-ContactDenialScalarText $Selection.RunId) -or
        !(Test-ContactDenialScalarText $Anchor.RunId) -or !(Test-ContactDenialScalarText $Selection.VectorSha256) -or
        $Selection.Mode -cne 'ContactDenial' -or
        $Selection.Addon -cne 'movement-rust' -or $Selection.RunId -cne $Anchor.RunId -or
        $Selection.VectorSha256 -cne '2C32DB2D3B2A470E2C0C2B80F50B1FE94730DC5F424DB4ECC7E69ADF902A6C10') {
        throw 'ContactDenial requires an explicitly reviewed original movement-rust scenario.'
    }
    foreach ($key in 'StartupRef','OwnerReleaseRef','SlotReviewRef','QpcDomainRef') {
        if ($Selection[$key] -isnot [string] -or [string]::IsNullOrWhiteSpace($Selection[$key])) {
            throw "ContactDenial is unavailable without independently supplied $key."
        }
    }
    foreach ($key in 'Run','Session','HostProcess','PlayerA','PlayerB') {
        if ($Selection[$key] -isnot [long] -or $Selection[$key] -le 0) {
            throw "ContactDenial is unavailable without typed original $key."
        }
    }
    if ($Selection.PlayerA -eq $Selection.PlayerB -or $Selection.WindowsInstance -isnot [uint64] -or !$Selection.WindowsInstance) {
        throw 'ContactDenial requires distinct original slots and an independently identified Windows instance.'
    }
    $plan = New-LiveContactDenialInputPlan $Anchor
    @{
        Anchor=@{}+$Anchor; Selection=@{}+$Selection; Plan=$plan
        ClientA=[ordered]@{Participant='A:1';Role='A';Attempt=1;Slot=1L;Player=$Selection.PlayerA;Script=$plan.ClientA}

    }
}

function Get-LiveContactDenialPassiveRequest($Scenario, $OriginalA) {
    $selection=$Scenario.Selection
    $a=$Scenario.ClientA
    if (!(Test-ContactDenialScalarText $selection.Mode) -or !(Test-ContactDenialScalarText $selection.RunId) -or
        !(Test-ContactDenialScalarText $selection.SlotReviewRef) -or !(Test-ContactDenialScalarText $Scenario.Plan.ClientA.Sha256) -or
        $selection.Mode -cne 'ContactDenial' -or $OriginalA -isnot [Collections.IDictionary] -or
        !(Test-ContactDenialScalarText $OriginalA.RunId) -or !(Test-ContactDenialScalarText $OriginalA.Participant) -or
        !(Test-ContactDenialScalarText $OriginalA.SlotReviewRef) -or !(Test-ContactDenialScalarText $OriginalA.ScriptSha256) -or
        $OriginalA.RunId -cne $selection.RunId -or $OriginalA.Participant -cne 'A:1' -or
        $OriginalA.Slot -isnot [long] -or $OriginalA.Slot -ne $a.Slot -or
        $OriginalA.Player -isnot [long] -or $OriginalA.Player -ne $a.Player -or
        $OriginalA.Process -isnot [long] -or $OriginalA.Process -le 0 -or $OriginalA.Process -eq $selection.HostProcess -or
        $OriginalA.SlotReviewRef -cne $selection.SlotReviewRef -or
        $OriginalA.SlotWitnessRef -isnot [string] -or [string]::IsNullOrWhiteSpace($OriginalA.SlotWitnessRef) -or
        $OriginalA.ScriptSha256 -cne $Scenario.Plan.ClientA.Sha256) {
        throw 'Passive B requires genuine original A assignment and its exact script binding.'
    }
    # A readiness, motion, ownership, confirmed ticks and QPC are not a start gate for B.
    [ordered]@{Participant='B:1';Role='B';Attempt=1;Slot=2L;Player=$selection.PlayerB;Script=$null}
}

function Test-ContactDenialScalarText($Value) {
    $Value -is [string] -and ![string]::IsNullOrWhiteSpace($Value)
}

# These observations are already authenticated by the authorized setup reviewer.
# References here join that evidence. They cannot establish native custody.
function Get-LiveContactDenialTiming($Selection, $Closure) {
    $lifetime = $Closure.Lifetime
    $scope = $Closure.SharedScope
    if ($lifetime -isnot [Collections.IDictionary] -or $scope -isnot [Collections.IDictionary]) {
        throw 'ContactDenial requires a closed launcher lifetime and separate observed Windows scope.'
    }
    foreach ($review in $lifetime, $scope) {
        if (!(Test-ContactDenialScalarText $review.RunId) -or
            !(Test-ContactDenialScalarText $Selection.RunId) -or
            !(Test-ContactDenialScalarText $review.CaptureRef) -or
            !(Test-ContactDenialScalarText $Closure.CaptureRef) -or $review.RunId -cne $Selection.RunId -or $review.Run -isnot [long] -or
            $review.Run -ne $Selection.Run -or $review.Session -isnot [long] -or
            $review.Session -ne $Selection.Session -or $review.CaptureRef -cne $Closure.CaptureRef) {
            throw 'ContactDenial timing review differs from the original run/session closure.'
        }
    }
    foreach ($key in 'ReviewRef','LauncherRef','ScopeRef','StartRef','ContinuityRef','TerminalRef','DrainRef') {
        if ($lifetime[$key] -isnot [string] -or [string]::IsNullOrWhiteSpace($lifetime[$key])) {
            throw "ContactDenial requires reviewed launcher lifetime $key."
        }
    }
    $inputs = $Closure.Inputs
    $domain = $inputs.Evidence.QpcOrder.Domain
    foreach ($key in 'ObservationRef','LifetimeReviewRef','LauncherRef','ScopeRef','Platform','Clock','DomainRef') {
        if (!(Test-ContactDenialScalarText $scope[$key])) {
            throw 'ContactDenial requires a distinct observed Windows QPC scope and original instance token.'
        }
    }
    foreach ($value in $domain.Platform, $domain.Clock, $domain.DomainRef, $domain.RunId,
        $Selection.QpcDomainRef, $inputs.Evidence.BaselineOrderRef) {
        if (!(Test-ContactDenialScalarText $value)) {
            throw 'ContactDenial requires a distinct observed Windows QPC scope and original instance token.'
        }
    }
    if ($scope.ObservationRef -ieq $lifetime.ReviewRef -or $scope.LifetimeReviewRef -cne $lifetime.ReviewRef -or
        $scope.LauncherRef -cne $lifetime.LauncherRef -or $scope.ScopeRef -cne $lifetime.ScopeRef -or
        $scope.Platform -cne 'Windows' -or $scope.Clock -cne 'QPC' -or
        $scope.DomainRef -cne $Selection.QpcDomainRef -or $scope.DomainRef -cne $inputs.Evidence.BaselineOrderRef -or
        $domain -isnot [Collections.IDictionary] -or $domain.Platform -cne $scope.Platform -or
        $domain.Clock -cne $scope.Clock -or $domain.DomainRef -cne $scope.DomainRef -or
        $domain.RunId -cne $Selection.RunId -or $domain.Run -isnot [long] -or $domain.Run -ne $Selection.Run -or
        $domain.Session -isnot [long] -or $domain.Session -ne $Selection.Session -or
        $domain.HostProcess -isnot [long] -or $domain.HostProcess -ne $Selection.HostProcess -or
        $scope.WindowsInstance -isnot [uint64] -or $scope.WindowsInstance -eq 0UL -or
        $scope.WindowsInstance -ne $Selection.WindowsInstance) {
        throw 'ContactDenial requires a distinct observed Windows QPC scope and original instance token.'
    }
    if ($domain.Contains('VerifiedSameBoot') -and
        ($domain.VerifiedSameBoot -isnot [bool] -or !$domain.VerifiedSameBoot)) {
        throw 'ContactDenial has contradictory same-boot evidence.'
    }

    $children = $lifetime.Children
    $captures = $scope.Captures
    if ($children -isnot [Collections.IDictionary] -or $children.Count -ne 3 -or
        $captures -isnot [Collections.IDictionary] -or $captures.Count -ne 3) {
        throw 'ContactDenial timing requires original Host, A:1 and B:1 capture associations.'
    }
    $expectedProcess = @{ Host = $Selection.HostProcess; 'A:1' = $inputs.Binding.Roles.A.Process; 'B:1' = $inputs.Binding.Roles.B.Process }
    $expectedCapture = @{ Host = $inputs.Anchor.HostObservationRef; 'A:1' = $inputs.Evidence.OriginalLines.A.SourceRef
        'B:1' = $inputs.Evidence.OriginalLines.B.SourceRef }
    $processes = [Collections.Generic.HashSet[long]]::new()
    $incarnations = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $sources = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($role in 'Host','A:1','B:1') {
        $child = $children[$role]
        if ($child -isnot [Collections.IDictionary] -or !(Test-ContactDenialScalarText $child.Participant) -or
            !(Test-ContactDenialScalarText $child.LauncherRef) -or !(Test-ContactDenialScalarText $child.CaptureRef) -or
            !(Test-ContactDenialScalarText $expectedCapture[$role]) -or !(Test-ContactDenialScalarText $captures[$role]) -or
            $child.Participant -cne $role -or
            $child.LauncherRef -cne $lifetime.LauncherRef -or $child.Process -isnot [long] -or
            $child.Process -le 0 -or $child.Process -ne $expectedProcess[$role] -or !$processes.Add($child.Process) -or
            $child.CaptureRef -cne $expectedCapture[$role] -or $child.CaptureRef -cne $captures[$role]) {
            throw "ContactDenial timing differs from original $role capture association."
        }
        foreach ($key in 'IncarnationRef','CaptureRef','StartRef','TerminalRef','DrainRef') {
            if ($child[$key] -isnot [string] -or [string]::IsNullOrWhiteSpace($child[$key])) {
                throw "ContactDenial timing requires original ${role} $key."
            }
        }
        if (!$incarnations.Add($child.IncarnationRef) -or !$sources.Add($child.CaptureRef)) {
            throw 'ContactDenial timing original incarnations and captures must be distinct.'
        }
    }

    $bound = @{} + $inputs
    $bound.Evidence = @{} + $inputs.Evidence
    $bound.Evidence.QpcOrder = @{} + $inputs.Evidence.QpcOrder
    $bound.Evidence.QpcOrder.Domain = @{} + $domain
    $bound.Evidence.QpcOrder.Domain.VerifiedSameBoot = $true
    @{ Inputs = $bound; WindowsInstance = $scope.WindowsInstance }
}
function Complete-LiveContactDenialScenario($Scenario, $OriginalA, $Closure) {
    $null = Get-LiveContactDenialPassiveRequest $Scenario $OriginalA
    $selection=$Scenario.Selection
    $inputs=$Closure.Inputs
    foreach ($value in $Closure.CaptureRef, $inputs.Anchor.RunId, $inputs.Anchor.HostObservationRef,
        $Scenario.Anchor.RunId, $Scenario.Anchor.HostObservationRef, $inputs.Evidence.SlotReviewRef,
        $selection.SlotReviewRef, $inputs.Evidence.QpcOrder.A.SlotWitnessRef, $OriginalA.SlotWitnessRef,
        $inputs.Evidence.QpcOrder.Domain.DomainRef, $selection.QpcDomainRef, $selection.RunId) {
        if (!(Test-ContactDenialScalarText $value)) {
            throw 'ContactDenial requires the same original closed pair, anchor, slot evidence and Windows QPC domain.'
        }
    }
    if ($Closure -isnot [Collections.IDictionary] -or $Closure.A -isnot [Collections.IDictionary] -or
        $Closure.B -isnot [Collections.IDictionary] -or $inputs -isnot [Collections.IDictionary] -or
        $inputs.Anchor.RunId -cne $Scenario.Anchor.RunId -or $inputs.Anchor.HostObservationRef -cne $Scenario.Anchor.HostObservationRef -or
        $inputs.Anchor.AnchorTick -ne $Scenario.Anchor.AnchorTick -or $inputs.Anchor.ObservedTick -ne $Scenario.Anchor.ObservedTick -or
        $inputs.Binding.Run -ne $selection.Run -or $inputs.Binding.Session -ne $selection.Session -or
        $inputs.Binding.HostProcess -ne $selection.HostProcess -or $inputs.Binding.Roles.A.Process -ne $OriginalA.Process -or
        $inputs.Binding.Roles.A.Player -ne $selection.PlayerA -or $inputs.Binding.Roles.B.Player -ne $selection.PlayerB -or
        $inputs.Evidence.SlotReviewRef -cne $selection.SlotReviewRef -or
        $inputs.Evidence.QpcOrder.A.SlotWitnessRef -cne $OriginalA.SlotWitnessRef -or
        $inputs.Evidence.QpcOrder.Domain.DomainRef -cne $selection.QpcDomainRef) {
        throw 'ContactDenial requires the same original closed pair, anchor, slot evidence and Windows QPC domain.'
    }
    $timing = Get-LiveContactDenialTiming $selection $Closure
    $physical = Compare-ContactPresenterRuns -A $Closure.A -B $Closure.B -WindowsInstance $timing.WindowsInstance -Inputs $timing.Inputs -Lifetime $Closure.Lifetime
    if ($physical.EvidenceRole -cne 'JoinedWindowsQpcOriginalStreams' -or
        $physical.Plan.ClientA.Sha256 -cne $Scenario.Plan.ClientA.Sha256 -or
        $physical.CueProjection.GuestVerdict -cne 'Missing-Daybreak') {
        throw 'Expected separate physical contact evidence and an unfilled guest verdict.'
    }
    [ordered]@{
        Mode='ContactDenial'; CaptureRef=$Closure.CaptureRef; Physical=$physical
        GuestVerdict='Missing-Daybreak'
    }
}

function Test-ContactDenialSlotInteger($Value) {
    ($Value -is [int] -or $Value -is [long] -or $Value -is [uint64]) -and $Value -gt 0
}

# Registration must already relate the original launcher capture to the actual
# native peer and epoch. The Host row itself does not carry a client capture ID.
function Convert-LiveContactDenialSlotAssignment($Scenario, $Header, $Fact, $Registration, [string] $Role) {
    $selection=$Scenario.Selection
    if ($Header -isnot [Collections.IDictionary] -or $Header.kind -isnot [string] -or
        $Header.kind -cne 'authorityCapture' -or !(Test-ContactDenialSlotInteger $Header.schemaVersion) -or $Header.schemaVersion -ne 1) {
        throw 'Original ContactDenial Host header is unavailable.'
    }
    foreach ($field in 'runId','sessionId','process') {
        if (!(Test-ContactDenialSlotInteger $Header[$field])) { throw 'Original ContactDenial Host header identity differs.' }
    }
    if ($selection.Mode -cne 'ContactDenial' -or $Header.runId -ne $selection.Run -or
        $Header.sessionId -ne $selection.Session -or $Header.process -ne $selection.HostProcess) {
        throw 'Original ContactDenial Host header identity differs.'
    }
    if ($Fact -isnot [Collections.IDictionary] -or $Fact.kind -isnot [string] -or $Fact.kind -cne 'gamePlayerSlot') {
        throw 'Original gamePlayerSlot fact is unavailable.'
    }
    foreach ($field in 'sequence','peer','player','epoch','slot','tick') {
        if (!(Test-ContactDenialSlotInteger $Fact[$field])) { throw "Invalid original gamePlayerSlot $field." }
    }
    if ($Role -cnotin 'A','B' -or $Registration -isnot [Collections.IDictionary]) {
        throw 'Original ContactDenial registration association is unavailable.'
    }
    foreach ($field in 'RunId','Participant','SlotReviewRef','SlotWitnessRef') {
        if (!(Test-ContactDenialScalarText $Registration[$field])) { throw "Missing original registration $field." }
    }
    $slot=if($Role -ceq 'A'){1L}else{2L}
    $player=if($Role -ceq 'A'){$selection.PlayerA}else{$selection.PlayerB}
    if ($Registration.RunId -cne $selection.RunId -or $Registration.Participant -cne "${Role}:1" -or
        $Registration.Process -isnot [long] -or $Registration.Process -le 0 -or $Registration.Process -eq $selection.HostProcess -or
        $Registration.SlotReviewRef -cne $selection.SlotReviewRef -or
        !(Test-ContactDenialSlotInteger $Registration.Peer) -or !(Test-ContactDenialSlotInteger $Registration.Epoch) -or
        !(Test-ContactDenialSlotInteger $Registration.Player) -or
        [uint64]$Registration.Peer -ne [uint64]$Fact.peer -or [uint64]$Registration.Epoch -ne [uint64]$Fact.epoch -or
        [uint64]$Registration.Player -ne [uint64]$Fact.player -or $Fact.player -ne $player -or
        $Fact.slot -ne $slot -or $Fact.tick -lt $Scenario.Plan.ObservedTick) {
        throw "Original gamePlayerSlot does not match original ${Role}:1 registration."
    }
    if (!(Test-ContactDenialSlotInteger $Registration.SlotSequence) -or
        !(Test-ContactDenialSlotInteger $Registration.SlotTick) -or
        [uint64]$Registration.SlotSequence -ne [uint64]$Fact.sequence -or
        [uint64]$Registration.SlotTick -ne [uint64]$Fact.tick) {
        throw "Retained slot witness occurrence differs for ${Role}:1."
    }
    [ordered]@{
        RunId=$Registration.RunId; Participant=$Registration.Participant; Process=$Registration.Process
        Player=$player; Slot=$slot; SlotReviewRef=$Registration.SlotReviewRef; SlotWitnessRef=$Registration.SlotWitnessRef
        ScriptSha256=$Registration.ScriptSha256
        Fact=[ordered]@{sequence=$Fact.sequence;peer=$Fact.peer;player=$Fact.player;epoch=$Fact.epoch;slot=$Fact.slot;tick=$Fact.tick}
    }
}

# Supply the complete retained slot-fact set for the original Host prefix,
# including any duplicate or competing row. No baseline or motion evidence.
function Get-LiveContactDenialPassiveRequestFromSlot($Scenario, $Header, [object[]] $SlotFacts, $OriginalRegistration) {
    if ($SlotFacts.Count -ne 1) { throw 'Expected exactly one original A gamePlayerSlot fact before passive B.' }
    $a=Convert-LiveContactDenialSlotAssignment $Scenario $Header $SlotFacts[0] $OriginalRegistration A
    @{ OriginalA=$a; ClientB=(Get-LiveContactDenialPassiveRequest $Scenario $a) }
}

function Complete-LiveContactDenialScenarioFromSlots($Scenario, $EarlyA, $Header, [object[]] $SlotFacts, $Registrations, $Closure) {
    if ($SlotFacts.Count -ne 2) { throw 'Expected exactly two original closed gamePlayerSlot facts.' }
    $a=Convert-LiveContactDenialSlotAssignment $Scenario $Header $SlotFacts[0] $Registrations.A A
    $b=Convert-LiveContactDenialSlotAssignment $Scenario $Header $SlotFacts[1] $Registrations.B B
    if ($EarlyA -isnot [Collections.IDictionary] -or $EarlyA.Fact -isnot [Collections.IDictionary] -or
        $EarlyA.Process -isnot [long] -or $EarlyA.Process -ne $a.Process -or $a.Process -eq $b.Process -or
        $a.SlotWitnessRef -ieq $b.SlotWitnessRef -or $a.Fact.peer -eq $b.Fact.peer -or $a.Fact.epoch -eq $b.Fact.epoch -or
        $a.Fact.sequence -ge $b.Fact.sequence -or $a.Fact.tick -gt $b.Fact.tick) {
        throw 'Closed gamePlayerSlot pair differs from the early original assignment or aliases an original.'
    }
    foreach ($field in 'RunId','Participant','SlotReviewRef','SlotWitnessRef','ScriptSha256') {
        if (!(Test-ContactDenialScalarText $EarlyA[$field]) -or $EarlyA[$field] -cne $a[$field]) {
            throw "Closed gamePlayerSlot pair differs from the early original assignment: $field."
        }
    }
    foreach ($field in 'Player','Slot') {
        if (!(Test-ContactDenialSlotInteger $EarlyA[$field]) -or [uint64]$EarlyA[$field] -ne [uint64]$a[$field]) {
            throw "Closed gamePlayerSlot pair differs from the early original assignment: $field."
        }
    }
    foreach ($field in 'sequence','peer','player','epoch','slot','tick') {
        if (!(Test-ContactDenialSlotInteger $EarlyA.Fact[$field]) -or
            [uint64]$EarlyA.Fact[$field] -ne [uint64]$a.Fact[$field]) { throw "Closed original A slot fact changed: $field." }
    }
    $roles=$Closure.Inputs.Binding.Roles
    $order=$Closure.Inputs.Evidence.QpcOrder
    foreach ($item in $a,$b) {
        $role=$item.Participant.Substring(0,1)
        # Both coordinates are Host ticks. The original slot precedes publication,
        # including when the first state is published during registration's tick.
        $baselineTick=$roles[$role].BaselineTick
        if ($baselineTick -isnot [long] -or $baselineTick -lt 1 -or [uint64]$item.Fact.tick -gt [uint64]$baselineTick) {
            throw "Closed original $role baseline precedes its slot or lacks a typed tick."
        }
        if ($roles[$role].Process -ne $item.Process -or $roles[$role].Peer -ne $item.Fact.peer -or
            $roles[$role].Epoch -ne $item.Fact.epoch -or $order[$role].SlotWitnessRef -cne $item.SlotWitnessRef) {
            throw "Closed original $role presenter association differs from its slot fact."
        }
    }
    Complete-LiveContactDenialScenario $Scenario $a $Closure
}

# The selected-case observer supplies the complete prefix or closed peer-row
# projection and an independently retained registration for the original capture.
function Join-LiveContactDenialPeerOccurrence($Scenario, $Fact, $Registration, $Client, [string] $Role) {
    if ($Client -isnot [Collections.IDictionary] -or $Registration -isnot [Collections.IDictionary]) {
        throw "Original ${Role}:1 client capture evidence is unavailable."
    }
    $header=$Client.Header
    $selection=$Scenario.Selection
    if ($header -isnot [Collections.IDictionary] -or $header.kind -isnot [string] -or
        $header.kind -cne 'capture' -or $header.role -isnot [string] -or $header.role -cne 'client' -or
        !(Test-ContactDenialSlotInteger $header.schemaVersion) -or $header.schemaVersion -ne 1) {
        throw "Original ${Role}:1 client capture header differs."
    }
    foreach ($field in 'runId','sessionId','process') {
        if (!(Test-ContactDenialSlotInteger $header[$field])) { throw "Invalid original client header $field." }
    }
    if ($header.runId -ne $selection.Run -or $header.sessionId -ne $selection.Session -or
        $header.process -ne $Registration.Process -or
        !(Test-ContactDenialScalarText $Registration.ClientCaptureRef) -or
        !(Test-ContactDenialScalarText $Client.CaptureRef) -or $Client.CaptureRef -cne $Registration.ClientCaptureRef) {
        throw "Original ${Role}:1 client capture association differs."
    }
    if ($Client.PeerRows -isnot [object[]] -or $Client.PeerRows.Count -ne 1) {
        throw "Expected one unambiguous original ${Role}:1 Connected observation."
    }
    $row=$Client.PeerRows[0]
    if ($row -isnot [Collections.IDictionary] -or $row.kind -isnot [string] -or $row.kind -cne 'gamePeerConnected') {
        throw "Expected one unambiguous original ${Role}:1 Connected observation."
    }
    if (!(Test-ContactDenialScalarText $Client.ConnectedRef) -or
        !(Test-ContactDenialScalarText $Registration.ConnectedRef) -or
        $Client.ConnectedRef -cne $Registration.ConnectedRef) {
        throw "Retained original ${Role}:1 Connected reference differs."
    }
    $association=[ordered]@{CaptureRef=$Client.CaptureRef; ConnectedRef=$Client.ConnectedRef}
    foreach ($field in 'sequence','elapsedNs','localEntity','localId') {
        $actual=$row[$field]
        $expected=$Registration["Connected$($field.Substring(0,1).ToUpperInvariant())$($field.Substring(1))"]
        foreach ($value in $actual,$expected) {
            if (($value -isnot [int] -and $value -isnot [long] -and $value -isnot [uint64]) -or $value -lt 0) {
                throw "Invalid original Connected $field."
            }
        }
        if (($field -ceq 'sequence' -and $actual -eq 0) -or [uint64]$actual -ne [uint64]$expected) {
            throw "Retained original ${Role}:1 Connected occurrence differs: $field."
        }
        $association[$field]=[uint64]$actual
    }
    $remote=$Fact.remoteId
    if (($remote -isnot [int] -and $remote -isnot [long] -and $remote -isnot [uint64]) -or
        $remote -lt 0 -or [uint64]$remote -ne $association.localId) {
        throw "Original ${Role}:1 Connected identity differs from Host slot remoteId."
    }
    $association
}

function Get-LiveContactDenialPassiveRequestFromPeer($Scenario, $Header, [object[]] $SlotFacts, $Registration, $Client) {
    if ($SlotFacts.Count -ne 1) { throw 'Expected exactly one original A gamePlayerSlot fact before passive B.' }
    $a=Convert-LiveContactDenialSlotAssignment $Scenario $Header $SlotFacts[0] $Registration A
    $peer=Join-LiveContactDenialPeerOccurrence $Scenario $SlotFacts[0] $Registration $Client A
    @{OriginalA=$a; OriginalPeer=$peer; ClientB=(Get-LiveContactDenialPassiveRequest $Scenario $a)}
}

function Complete-LiveContactDenialScenarioFromPeers($Scenario, $Early, $Header, [object[]] $SlotFacts, $Registrations, $Clients, $Closure) {
    if ($SlotFacts.Count -ne 2) { throw 'Expected exactly two original closed gamePlayerSlot facts.' }
    $a=Join-LiveContactDenialPeerOccurrence $Scenario $SlotFacts[0] $Registrations.A $Clients.A A
    $b=Join-LiveContactDenialPeerOccurrence $Scenario $SlotFacts[1] $Registrations.B $Clients.B B
    $original=$Early.OriginalPeer
    if ($Early -isnot [Collections.IDictionary] -or $original -isnot [Collections.IDictionary] -or
        !(Test-ContactDenialScalarText $original.CaptureRef) -or $a.CaptureRef -cne $original.CaptureRef -or
        !(Test-ContactDenialScalarText $original.ConnectedRef) -or $a.ConnectedRef -cne $original.ConnectedRef -or
        $a.CaptureRef -ieq $b.CaptureRef -or
        $a.ConnectedRef -ieq $b.ConnectedRef -or $a.localId -eq $b.localId) {
        throw 'Closed Connected pair differs from the early capture or aliases an original.'
    }
    foreach ($field in 'sequence','elapsedNs','localEntity','localId') {
        if ($original[$field] -isnot [uint64] -or $a[$field] -ne $original[$field]) {
            throw "Closed original A Connected occurrence changed: $field."
        }
    }
    if ($a.CaptureRef -cne $Closure.Inputs.Evidence.OriginalLines.A.SourceRef -or
        $b.CaptureRef -cne $Closure.Inputs.Evidence.OriginalLines.B.SourceRef) {
        throw 'Closed Connected pair differs from the original presenter capture references.'
    }
    Complete-LiveContactDenialScenarioFromSlots $Scenario $Early.OriginalA $Header $SlotFacts $Registrations $Closure
}

# The existing original Host observer supplies the bound anchor. This step
# materializes A's one authored script before any A allocation.
function New-LiveContactDenialCallerPlan($Selection, $OriginalHostAnchor) {
    if ($Selection -isnot [Collections.IDictionary] -or $OriginalHostAnchor -isnot [Collections.IDictionary]) {
        throw 'Original Host anchor observation unavailable.'
    }
    foreach ($field in 'Run','Session','HostProcess') {
        if ($OriginalHostAnchor[$field] -isnot [long] -or $OriginalHostAnchor[$field] -le 0 -or
            $OriginalHostAnchor[$field] -ne $Selection[$field]) {
            throw "Original Host anchor identity differs: $field."
        }
    }
    New-LiveContactDenialScenario $Selection $OriginalHostAnchor
}

# Use the independently retained A prefix. Baselines and motion remain closed
# evidence and never delay the original passive B request.
function Get-LiveContactDenialCallerPassiveB($Scenario, $OriginalA) {
    if ($OriginalA -isnot [Collections.IDictionary] -or $OriginalA.SlotFacts -isnot [object[]]) {
        throw 'Original A slot and connected prefix unavailable.'
    }
    Get-LiveContactDenialPassiveRequestFromPeer $Scenario $OriginalA.Header $OriginalA.SlotFacts $OriginalA.Registration $OriginalA.Client
}

# Only completed original readbacks may enter the closed physical comparator.
# Keep review, stream and occurrence inputs from their existing evidence owners.
function Complete-LiveContactDenialCaller($Scenario, $Early, $Closed, $AReadback, $BReadback) {
    if ($Closed -isnot [Collections.IDictionary] -or $Closed.SlotFacts -isnot [object[]] -or
        $Closed.Evidence -isnot [Collections.IDictionary]) {
        throw 'Original closed encounter evidence unavailable.'
    }
    if ($AReadback -isnot [Collections.IDictionary] -or $BReadback -isnot [Collections.IDictionary]) {
        throw 'Both original completed presenter readbacks are required.'
    }
    $closure=@{}+$Closed.Evidence
    if ($closure.ContainsKey('A') -or $closure.ContainsKey('B')) {
        throw 'Presenter readbacks require the separate original completed inputs.'
    }
    $closure.A=$AReadback
    $closure.B=$BReadback
    Complete-LiveContactDenialScenarioFromPeers $Scenario $Early $Closed.Header $Closed.SlotFacts $Closed.Registrations $Closed.Clients $closure
}
