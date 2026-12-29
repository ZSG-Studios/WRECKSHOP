param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='hidden-position-leak'; Error='position-hidden/B:1 confirmed state mismatch'; Change={
        param($t) (Get-BObservation $t position-hidden).positionMm = @(3,0,0) } }
'hidden-position-leak'
