param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='wrong-epoch'; Error='Unexpected recipient b-clean-rejoin/B:1'; Change={
        param($t) (Get-BObservation $t b-clean-rejoin).epoch = 1 } }
'wrong-epoch'
