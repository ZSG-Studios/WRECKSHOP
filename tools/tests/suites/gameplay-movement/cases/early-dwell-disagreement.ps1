param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$movement = New-MovementObservationFixture $Inputs.CaseDirectory
$ctx = $movement.Context
$null = Confirm-LiveAuthorityEvidence $ctx $movement.Record
Assert-MovementRefusal @{id='early-dwell-disagreement';reason='host and recipient disagree at tick 144';read={
        $ctx.earlyAuthority.commits['144'].snapshot.contacts=2
        try { Confirm-LiveEarlyMovement $ctx $movement.Plan } finally { $ctx.earlyAuthority.commits['144'].snapshot.contacts=1 }
    }}
'early-dwell-disagreement'
