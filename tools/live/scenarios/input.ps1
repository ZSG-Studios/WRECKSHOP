#Requires -Version 7.2
# Pure scenario input and clock materialization. The session owner handles observations and processes.

function Get-LiveScenarioTick([long]$AnchorTick,[int]$Offset) {
    if ($AnchorTick -lt 0 -or $Offset -lt 0 -or $AnchorTick -gt ([long]::MaxValue - $Offset)) {
        throw 'Invalid authority tick for the live scenario'
    }
    $AnchorTick + $Offset
}

function Get-LiveScenarioInput([hashtable]$Scenario,[string]$Participant,[long]$AnchorTick) {
    if ($Scenario.SchemaVersion -ne 1 -or $Scenario.TickRateHz -ne 60 -or $Scenario.InputLeadTicks -ne 6) {
        throw 'Unexpected live scenario input contract'
    }
    if (!$Scenario.Scripts.ContainsKey($Participant) -or !($Scenario.Scripts.Keys -ccontains $Participant)) {
        throw "No input script for $Participant"
    }
    $previous = -1L
    foreach ($block in $Scenario.Scripts[$Participant]) {
        $count = if ($block.ContainsKey('Count')) { $block['Count'] } else { 1 }
        if ($block.Action -cnotin @('take','release','left','right') -or
            $block.Tick -isnot [int] -or $block.Tick -lt $Scenario.InputLeadTicks -or
            $count -isnot [int] -or $count -lt 1 -or $count -gt 20 -or
            ($count -gt 1 -and $block.Action -cin @('take','release'))) {
            throw "Invalid input block for $Participant"
        }
        for ($i = 0; $i -lt $count; $i++) {
            $target = Get-LiveScenarioTick $AnchorTick ($block.Tick + $i)
            if ($target -le $previous) { throw "Invalid target ordering for $Participant" }
            $previous = $target
            $send = $target - $Scenario.InputLeadTicks
            '{0} {1} {2}' -f $send.ToString([Globalization.CultureInfo]::InvariantCulture),
                $target.ToString([Globalization.CultureInfo]::InvariantCulture),$block.Action
        }
    }
}
