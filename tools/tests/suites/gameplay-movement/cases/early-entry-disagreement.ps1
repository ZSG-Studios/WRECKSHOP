param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$movement = New-MovementObservationFixture $Inputs.CaseDirectory
$ctx = $movement.Context
$null = Confirm-LiveAuthorityEvidence $ctx $movement.Record
Assert-MovementRefusal @{id='early-entry-disagreement';reason='host and recipient disagree at tick 84';read={
        $ctx.earlyAuthority.commits['84'].snapshot.positionMm[0]=0
        try { Confirm-LiveEarlyMovement $ctx $movement.Plan } finally { $ctx.earlyAuthority.commits['84'].snapshot.positionMm[0]=10 }
    }}
'early-entry-disagreement'
