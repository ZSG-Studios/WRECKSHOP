param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Invoke-VariantScenario 'expired-replacement' @{Proof='crash-rejoin-inside-timeout'; ExpiryEquality=$true; Error='*before expiry*'}
