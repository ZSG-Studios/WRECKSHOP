param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../receipt.ps1"
foreach ($participant in $scriptPins.Keys) {
    $script=$original.Scripts[$participant]
    if ($script.Sha256 -cne $scriptPins[$participant] -or $script.Path -cne $refs[$participant].Path) {
        throw "Frozen Full script differs for $participant."
    }
}
if ($original.Contains('FullDisplay') -or $original.Steps.Count -ne 46 -or $original.AnchorTick -ne 3000 -or
    $original.Signals['position-hidden'].Tick -ne 4294 -or $prepared.AnchorSourceTick -ne 300 -or
    $prepared.AnchorLeadTicks -ne 2700 -or $prepared.Expected.Samples.Count -ne 25 -or
    @($prepared.Expected.Samples | ForEach-Object To).Count -ne 44 -or
    (Get-PK39Sha256 $prepared.FullDisplayReview.PlanBytes) -cne $annotationSha256) {
    throw 'Materialized inputs differ from the independent frozen Full expectations.'
}
$opened=ReadProjection $prepared
if(($opened.Schedule.Transitions.WakeOffset -join ',') -cne '1240,1320,1400'){throw 'Wrong synthetic wake schedule.'}
'PASS: typed synthetic Full reader with exact 25/44 and all three wakes.'
