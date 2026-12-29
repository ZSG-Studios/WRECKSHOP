param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='rejoin-cue'; Error='b-clean-rejoin/B:2 cue mismatch'; Change={
        param($t) (Get-BObservation $t b-clean-rejoin).cueIds = @('first') } }
'rejoin-cue'
