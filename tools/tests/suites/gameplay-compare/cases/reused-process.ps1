param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='reused-process'; Error='b-crash-rejoin/B:3 confirmed tick or process mismatch'; Change={
        param($t) (Get-BObservation $t b-crash-rejoin).process = 'p-b' } }
'reused-process'
