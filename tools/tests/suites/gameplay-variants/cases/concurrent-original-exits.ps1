param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Invoke-VariantScenario 'concurrent-original-exits' @{Proof='concurrent-same-player'; ExitAfterPresentation=$true}
