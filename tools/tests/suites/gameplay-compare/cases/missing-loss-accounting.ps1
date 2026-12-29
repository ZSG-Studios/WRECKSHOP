param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='missing-loss-accounting'; Error='Missing or dropped trace records'; Change={
        param($t) $t.Remove('droppedRecords') } }
'missing-loss-accounting'
