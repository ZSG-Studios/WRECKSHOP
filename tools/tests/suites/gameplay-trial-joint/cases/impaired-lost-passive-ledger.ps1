#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$leg='impaired'
$kind='lost passive ledger'
$fixture=New-RP45Case $leg
$terminal=$fixture.AuthorityCapture[-3]
$terminal.finalTick=if ($leg -ceq 'zero') {1057} else {2057}
$expected='Malformed or mismatched selected Host finish'
$fixture.ClientB.Lines[-1]="client_trial_source_end segment_tick=$($fixture.SegmentAnchorTick) mode=passive ledger=unavailable app_exit_ok=true pf1_closed=Some(true)"; $expected='unavailable'
try { $status=(Invoke-RP46Joint $fixture).Status } catch { $status=$_.Exception.Message }
if ($status -cne $expected) { throw "$leg $kind expected $expected observed $status" }
"$leg $kind => $status"
