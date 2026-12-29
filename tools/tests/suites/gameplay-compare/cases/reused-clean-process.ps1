param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='reused-clean-process'; Error='b-clean-rejoin/B:2 confirmed tick or process mismatch'; Change={
        param($t) (Get-BObservation $t b-clean-rejoin).process = 'p-b' } }
'reused-clean-process'
