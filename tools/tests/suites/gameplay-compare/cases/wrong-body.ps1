param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='wrong-body'; Error='b-entry/B:1 body identity mismatch'; Change={
        param($t) (Get-BObservation $t b-entry).bodyId = 'other-body' } }
'wrong-body'
