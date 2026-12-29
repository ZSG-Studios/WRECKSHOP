param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Invoke-VariantScenario 'wrong-presentation-process' @{Proof='concurrent-same-player'; WrongProcess=$true; Error='*does not match the replacement process*'}
