param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../bridge.ps1"
$mode='EarlyMovement'
$null=Assert-FullDisplayNormalizationRoute '' '' @{mode=$mode} @{mode=$mode} $envelope.OriginalPlan
MustRefuse "$mode explicit Full review" 'requires an ordinary annotated Full' {
    Assert-FullDisplayNormalizationRoute 'synthetic-envelope.json' $externalPin @{mode=$mode} @{mode=$mode} $plan
}
