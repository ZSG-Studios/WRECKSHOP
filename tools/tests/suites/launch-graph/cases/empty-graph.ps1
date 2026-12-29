param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

Assert-GraphFailure 'empty role graph' { ConvertFrom-LiveCargoTree @() }
