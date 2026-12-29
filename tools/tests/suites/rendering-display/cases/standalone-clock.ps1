param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../common.ps1"
$plan = New-DisplayReadinessPlan (New-DisplayScenarioScratch Readiness)
# An ambient planner import must not make this standalone check pass.
function Get-LiveScenarioTick { throw 'Display schedule used an ambient clock' }
. "$tools/live/scenarios/full-display.ps1"
$schedule = New-LiveFullDisplaySchedule $plan 4000
if (($schedule.Requests.WakeTick -join '/') -cne '5240/5320/5400') { throw 'Standalone display wakes differ' }
'PASS standalone display schedule loads its own clock'
