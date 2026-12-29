param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Invoke-VariantScenario 'immediate-after-crash' @{Proof='crash-rejoin-inside-timeout'}
