param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../bridge.ps1"
MustRefuse 'missing explicit review' 'Missing independently reviewed closed Full' {
    Assert-FullDisplayNormalizationRoute '' '' $launch $closed $plan
}
