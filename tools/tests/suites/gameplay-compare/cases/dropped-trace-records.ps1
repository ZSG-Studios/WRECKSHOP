param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='loss'; Error='Missing or dropped trace records'; Change={
        param($t) $t.droppedRecords = 1 } }
'loss'
