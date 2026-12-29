#Requires -Version 7.2
. "$PSScriptRoot/input.ps1"

function Get-LiveLaneLimitPlan {
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateRange(1,[long]::MaxValue)][long] $AnchorTick)

    # A owns the body before passive B joins, as in the ordinary local case.
    $blocks = @(
        @{ Tick=30; Action='take' }
        foreach ($leg in @(
            @{ Start=812; Count=890; Action='left' }
            @{ Start=1710; Count=1; Action='left' }
            @{ Start=1720; Count=1; Action='right' }
            @{ Start=1740; Count=1799; Action='right' }
            @{ Start=3548; Count=1; Action='right' }
            @{ Start=3558; Count=1; Action='left' }
        )) {
            for ($offset=0; $offset -lt $leg.Count; $offset+=20) {
                @{
                    Tick=$leg.Start+$offset
                    Count=[Math]::Min(20,$leg.Count-$offset)
                    Action=$leg.Action
                }
            }
        }
    )
    $fixture = @{ SchemaVersion=1; TickRateHz=60; InputLeadTicks=6; Scripts=@{'A:1'=$blocks} }
    $checkpoints = foreach ($row in @(
        @{ Id='negative-limit'; Offset=1701; Action='left'; Before=-8990; After=-9000 }
        @{ Id='negative-outward'; Offset=1710; Action='left'; Before=-9000; After=-9000 }
        @{ Id='negative-recovery'; Offset=1720; Action='right'; Before=-9000; After=-8990 }
        @{ Id='positive-limit'; Offset=3538; Action='right'; Before=8990; After=9000 }
        @{ Id='positive-outward'; Offset=3548; Action='right'; Before=9000; After=9000 }
        @{ Id='positive-recovery'; Offset=3558; Action='left'; Before=9000; After=8990 }
    )) {
        $row.Tick = Get-LiveScenarioTick $AnchorTick $row.Offset
        $row
    }
    @{
        AnchorTick=$AnchorTick
        FirstABaselineByTick=(Get-LiveScenarioTick $AnchorTick 20)
        AOwnedTick=(Get-LiveScenarioTick $AnchorTick 184)
        PassiveBBaselineByTick=(Get-LiveScenarioTick $AnchorTick 784)
        Rows=@(Get-LiveScenarioInput $fixture 'A:1' $AnchorTick)
        Checkpoints=@($checkpoints)
    }
}
