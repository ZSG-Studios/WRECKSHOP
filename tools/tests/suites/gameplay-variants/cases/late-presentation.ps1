param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Invoke-VariantScenario 'late-presentation' @{Proof='concurrent-same-player'; LatePresentation=$true; Error='*lacked observed overlap*'}
