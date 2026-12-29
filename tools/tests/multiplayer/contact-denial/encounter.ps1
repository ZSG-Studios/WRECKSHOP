#Requires -Version 7.2
. "$PSScriptRoot/../../../live/scenarios/contact-denial.ps1"
. "$PSScriptRoot/adapter.ps1"
. "$PSScriptRoot/physical-authority.ps1"
. "$PSScriptRoot/cues.ps1"
. "$PSScriptRoot/order.ps1"

# All inputs are already typed and independently bound by the evidence caller.
# The required external references are compared, never generated here.
function Measure-LiveContactDenialEvidence {
    param(
        [Collections.IDictionary] $Anchor, [object[]] $Baselines, [object[]] $Scripts,
        [Collections.IDictionary] $Binding, [Collections.IDictionary] $Journal,
        [Collections.IDictionary] $Clients, [Collections.IDictionary] $Evidence, $Plan
    )
    if (!$Evidence) { throw 'Missing independent contact encounter evidence.' }
    foreach ($name in 'RunId','HostObservationRef','DeniedReadRef','RestoredReadRef',
        'DeniedBeginRef','RestoredBeginRef','CueCoverageRef','BaselineOrderRef') {
        if ($Evidence[$name] -isnot [string] -or !$Evidence[$name]) {
            throw "Missing independent contact encounter evidence: $name"
        }
    }
    foreach ($name in 'Run','Session','HostProcess','AnchorTick','BodyId') {
        if ($Evidence[$name] -isnot [long] -or $Evidence[$name] -le 0 -or
            $Binding[$name] -isnot [long] -or $Binding[$name] -ne $Evidence[$name]) {
            throw "Contact encounter identity differs: $name"
        }
    }
    if ($Evidence.RunId -cne $plan.RunId -or $Evidence.HostObservationRef -cne $plan.HostObservationRef -or
        $plan.AnchorTick -ne $Binding.AnchorTick) {
        throw 'Contact encounter anchor evidence differs.'
    }
    if ($Evidence.OriginalLines -isnot [Collections.IDictionary]) { throw 'Missing independently retained original client lines.' }
    $body = $Binding.BodyId.ToString([Globalization.CultureInfo]::InvariantCulture)
    foreach ($role in 'A','B') {
        $baseline = @($Baselines | Where-Object Participant -CEQ "${role}:1")[0]
        $identity = $Binding.Roles[$role]
        $original = $Evidence.OriginalLines[$role]
        if ($original -isnot [Collections.IDictionary] -or $original.BaselineRef -isnot [string] -or
            $original.BaselineRef -cne $baseline.SourceRef -or $baseline.Line -isnot [long] -or
            $original.BaselineLine -isnot [long] -or $original.BaselineLine -ne $baseline.Line) {
            throw "Independent baseline line binding differs: $role"
        }
        if ($identity.Process -isnot [long] -or $identity.Process -ne $baseline.Process -or
            $identity.BaselineTick -isnot [long] -or $identity.BaselineTick -ne $baseline.Tick -or
            $baseline.BodyId -cne $body -or $baseline.Epoch -isnot [long] -or $baseline.Epoch -lt 1 -or
            $identity.Epoch -isnot [long] -or $identity.Epoch -ne $baseline.Epoch) {
            throw "Contact encounter baseline differs: $role"
        }
    }
    $physical = Convert-LiveContactPhysicalAuthority -Binding $Binding -Journal $Journal
    $cue = Read-ContactCueProjection -Binding $Binding -Journal $Journal -Authority $physical.Authority -Clients $Clients -OriginalLines $Evidence.OriginalLines
    $verdict = Compare-QA46PhysicalTrial -AnchorTick $plan.AnchorTick -BodyId $body -Authority $physical.Authority -Evidence $Evidence -Cues $cue.Cues
    [pscustomobject]@{ EvidenceRole='OfflineNumericFixture'; Plan=$plan; Authority=$physical.Authority; CueProjection=$cue; Comparison=$verdict }
}

# Prospective callers must independently authenticate the retained sources and
# actual A-first slot assignment and a common Windows QPC domain.
function Compare-LiveContactDenialEncounter {
    param(
        [Collections.IDictionary] $Anchor, [object[]] $Baselines, [object[]] $Scripts,
        [Collections.IDictionary] $Binding, [Collections.IDictionary] $Journal,
        [Collections.IDictionary] $Clients, [Collections.IDictionary] $Evidence
    )
    if (!$Evidence) { throw 'Missing independent contact encounter evidence.' }
    $joined = Assert-LiveContactDenialQpcOrder $Anchor $Baselines $Scripts $Binding $Evidence
    $result = Measure-LiveContactDenialEvidence @PSBoundParameters -Plan $joined.Plan
    $result.EvidenceRole = 'JoinedWindowsQpcOriginalStreams'
    $result | Add-Member -NotePropertyName CausalEvidence -NotePropertyValue $joined.CausalEvidence
    $result
}
