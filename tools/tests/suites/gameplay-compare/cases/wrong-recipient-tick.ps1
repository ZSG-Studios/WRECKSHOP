param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='wrong-tick'; Error='b-entry/B:1 confirmed tick or process mismatch'; Change={
        param($t) (Get-BObservation $t b-entry).tick-- } }
'wrong-tick'
