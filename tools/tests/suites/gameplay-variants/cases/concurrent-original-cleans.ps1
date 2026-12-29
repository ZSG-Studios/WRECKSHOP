param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Invoke-VariantScenario 'concurrent-original-cleans' @{Proof='concurrent-same-player'}
