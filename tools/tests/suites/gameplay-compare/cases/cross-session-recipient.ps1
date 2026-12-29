param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='cross-session'; Error='b-entry/B:1 recipient provenance mismatch'; Change={
        param($t) (Get-BObservation $t b-entry).sessionId = 'other-session' } }
'cross-session'
