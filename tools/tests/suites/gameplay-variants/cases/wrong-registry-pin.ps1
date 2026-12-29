param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Invoke-VariantScenario 'wrong-registry-pin' @{Proof='concurrent-same-player'; WrongPin=$true; Error='*registry differs*'}
