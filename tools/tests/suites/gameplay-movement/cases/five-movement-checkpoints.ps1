param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$movement = New-MovementObservationFixture $Inputs.CaseDirectory
$ctx = $movement.Context
$mode = 'EarlyMovement'
$ctx.mode = $mode
$attempt = if ($mode -ceq 'Protocol') { 2 } else { 1 }
$ctx.children[1].record.attempt = $attempt
$ctx.phases[4].attempt = $attempt
$null = Confirm-LiveAuthorityEvidence $ctx $movement.Record
$proof = Confirm-LiveEarlyMovement $ctx $movement.Plan
if ($proof.entry.hostSequence -ne 4 -or $proof.held.hostSequence -ne 5) { throw 'Wrong entry or dwell commit' }
'five-movement-checkpoints'
