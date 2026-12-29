#Requires -Version 7.2
. "$PSScriptRoot/../../../live/scenarios/input.ps1"

function Get-QA46TrialInput([long] $AnchorTick) {
    if ($AnchorTick -le 0) { throw 'Missing authority anchor' }
    $plan = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/expected.psd1"
    Get-LiveScenarioInput $plan 'A:1' $AnchorTick
}

# Inputs must be projections of independently bound, complete closed streams.
# This comparison cannot measure provenance or completeness of the source streams.
function Compare-QA46PhysicalTrial(
    [long] $AnchorTick, [string] $BodyId, [object[]] $Authority,
    [System.Collections.IDictionary] $Evidence, [object[]] $Cues
) {
    if ($AnchorTick -le 0 -or !$BodyId) { throw 'Missing trial identity' }
    $plan = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/expected.psd1"
    $i = 0
    $begins = @{}
    foreach ($span in $plan.Physical) {
        foreach ($offset in $span.From..$span.To) {
            if ($i -ge $Authority.Count) { throw "Missing authority tick +$offset" }
            $row = $Authority[$i++]
            $tick = Get-LiveScenarioTick $AnchorTick $offset
            if ($row.Tick -isnot [long] -or $row.Tick -ne $tick -or $row.BodyId -isnot [string] -or $row.BodyId -cne $BodyId -or
                $row.Owner -isnot [string] -or $row.Owner -cne 'A:1' -or $row.Xmm -isnot [int] -or $row.Xmm -ne $span.Xmm -or
                $row.Ymm -isnot [int] -or $row.Ymm -ne 0 -or $row.Zmm -isnot [int] -or $row.Zmm -ne 0 -or
                $row.Hits -isnot [int] -or $row.Hits -ne $span.Hits -or
                $row.Inside -isnot [bool] -or $row.Inside -ne $span.Inside -or $row.Edge -isnot [string] -or $row.Edge -cne $span.Edge) {
                throw "Physical mismatch at +$offset"
            }
            if ($span.Edge -ceq 'begin') {
                if ($row.EdgeRef -isnot [string] -or !$row.EdgeRef) { throw "Missing begin reference at +$offset" }
                $begins[$offset] = $row.EdgeRef
            }
        }
    }
    if ($i -ne $Authority.Count) { throw 'Extra authority rows' }
    $denied = $begins[$plan.DeniedBeginOffset]
    $restored = $begins[$plan.RestoredBeginOffset]
    if ($denied -ceq $restored) { throw 'Begin reference reused' }
    foreach ($key in 'DeniedReadRef','RestoredReadRef','CueCoverageRef') {
        if ($Evidence[$key] -isnot [string] -or !$Evidence[$key]) { throw "Missing external $key" }
    }
    if ($Evidence.DeniedReadRef -ceq $Evidence.RestoredReadRef -or
        $Evidence.DeniedBeginRef -isnot [string] -or $Evidence.DeniedBeginRef -cne $denied -or $Evidence.RestoredBeginRef -isnot [string] -or $Evidence.RestoredBeginRef -cne $restored) {
        throw 'External verdicts do not bind distinct begins'
    }
    if ($Cues.Count -ne 3) { throw 'Expected one commit and two confirmed deliveries' }
    $cue = $Cues[0]
    $cueTick = Get-LiveScenarioTick $AnchorTick $plan.RestoredCueOffset
    $sourceRefs = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $roles = @('Host','A:1','B:1')
    for ($index = 0; $index -lt $roles.Count; $index++) {
        $row = $Cues[$index]
        if ($row.Role -isnot [string] -or $row.Role -cne $roles[$index] -or $row.CommittedTick -isnot [long] -or $row.CommittedTick -ne $cueTick -or
            $row.BeginRef -isnot [string] -or $row.BeginRef -cne $restored -or $row.Id -isnot [string] -or !$row.Id -or $row.Id -cne $cue.Id -or
            $row.BodyId -isnot [string] -or $row.BodyId -cne $BodyId -or $row.SourceRef -isnot [string] -or !$row.SourceRef -or
            !$sourceRefs.Add($row.SourceRef)) {
            throw "Restored cue mismatch at $($roles[$index])"
        }
    }
    [pscustomobject]@{ ComparedAuthorityRows=$i; RestoredCueId=$cue.Id; ExternalVerdictsCompared=2 }
}
