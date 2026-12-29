param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = 'AddonDenial'
. Initialize-D29Fixture
. Initialize-D29Projection
Assert-OriginalD29Plan
$control=@($actual.Plan.Steps|Where-Object Action -CEQ 'Control')
if($actual.Plan.Steps.Count -ne 46 -or ($control.Control -join '|') -cne ($originalControls -join '|') -or
    ($control.BeforeTick -join '|') -cne $originalFences -or $actual.Plan.ContainsKey('FullDisplay')){
    throw 'Distinct denial scope or deadline changed'
}
"PASS d29-$case-exact-projection"
