param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='aliased-clean-process'; Error='Process identities must be distinct'; Change={
        param($t) $t.processes.BClean = $t.processes.B } }
'aliased-clean-process'
