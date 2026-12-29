# Standalone normalization loads this schedule without the scenario planner.
. "$PSScriptRoot/input.ps1"

# The ordinary Full plan owns only wake times. No admission, acceptance or registered target here.
function New-LiveFullDisplaySchedule([hashtable]$Plan, $AnchorTick) {
    if (($AnchorTick -isnot [long] -and $AnchorTick -isnot [int]) -or $AnchorTick -le 0 -or
        ($Plan.AnchorTick -isnot [long] -and $Plan.AnchorTick -isnot [int]) -or
        $AnchorTick -ne $Plan.AnchorTick -or $Plan.ContainsKey('FullDisplay') -or
        $Plan.SchemaVersion -ne 1 -or $Plan.Experience -cne 'movement' -or
        $Plan.Subject -cne 'experiences/movement/multiplayer' -or $Plan.Steps.Count -ne 46 -or
        $Plan.Steps[0].Action -cne 'Start' -or $Plan.Steps[0].Role -cne 'Host' -or
        $Plan.Steps[1].Action -cne 'Wait' -or $Plan.Steps[1].Role -cne 'Host' -or
        $Plan.Steps[1].Signal -cne 'host-ready') {
        throw 'Expected the complete unannotated Full movement plan and matching base'
    }
    $names = 'movement-denied','position-hidden','contact-hidden','grants-restored'
    $samples = 1214,1294,1376,1469
    $positions = @(for ($i=0; $i -lt $Plan.Steps.Count; $i++) {
        $entry = $Plan.Steps[$i]
        if ($entry.Action -ceq 'Wait' -and $entry.Signal -cin $names) { $i }
    })
    if ($positions.Count -ne 4) { throw 'Missing or repeated display checkpoint' }
    $ticks = for ($i=0; $i -lt 4; $i++) {
        $wait = $Plan.Steps[$positions[$i]]
        $signal = $Plan.Signals[$names[$i]]
        if ($wait.Role -cne 'Host' -or $wait.Signal -cne $names[$i] -or
            $signal.Kind -cne 'ConfirmedTick' -or $signal.SourceRole -cne 'Host' -or
            ($signal.Tick -isnot [long] -and $signal.Tick -isnot [int]) -or
            $signal.Tick -ne (Get-LiveScenarioTick $AnchorTick $samples[$i])) {
            throw 'Full display checkpoint changed'
        }
        [long]$signal.Tick
    }
    $steps = 'HidePosition','HideContact','Restore'
    $wake = 1240,1320,1400
    $before = 1280,1360,1440
    $requests = for ($i=0; $i -lt 3; $i++) {
        $entry = $Plan.Steps[$positions[$i]+1]
        if ($positions[$i+1] -ne $positions[$i]+2 -or $entry.Role -cne 'Host' -or
            $entry.Action -cne 'Control' -or $entry.Control -cne $names[$i+1] -or
            ($entry.BeforeTick -isnot [long] -and $entry.BeforeTick -isnot [int]) -or
            $entry.BeforeTick -ne (Get-LiveScenarioTick $AnchorTick $before[$i])) {
            throw 'Full display fence or adjacency changed'
        }
        [ordered]@{
            Step=$steps[$i]; PriorTick=$ticks[$i]; WakeTick=Get-LiveScenarioTick $AnchorTick $wake[$i]
            BeforeTick=[long]$entry.BeforeTick; SampleTick=$ticks[$i+1]
        }
    }
    [ordered]@{SchemaVersion=1; AnchorTick=[long]$AnchorTick; Requests=$requests}
}
