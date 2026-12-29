param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='bad-number'; Error='b-entry/B:1 invalid revision'; Change={
        param($t) (Get-BObservation $t b-entry).revision = '9' } }
'bad-number'
