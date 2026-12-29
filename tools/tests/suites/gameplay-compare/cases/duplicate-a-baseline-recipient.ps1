param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='duplicate'; Error='Duplicate recipient a-baseline/A:1'; Change={
        param($t) $t.recipients += $t.recipients[0] } }
'duplicate'
