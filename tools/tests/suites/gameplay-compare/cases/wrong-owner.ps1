param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='wrong-owner'; Error='contention-a/B:1 confirmed state mismatch'; Change={
        param($t) (Get-BObservation $t contention-a).owner = 'B' } }
'wrong-owner'
