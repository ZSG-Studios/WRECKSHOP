param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Invoke-VariantScenario 'missing-producer' @{Proof='concurrent-same-player'; MissingProducer=$true; Error='*missed the host tick deadline*'}
