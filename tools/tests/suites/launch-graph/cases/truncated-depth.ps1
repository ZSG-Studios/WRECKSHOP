param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

Assert-GraphFailure 'Unexpected Cargo tree depth' { ConvertFrom-LiveCargoTree @($fixture[0], $fixture[2]) }
