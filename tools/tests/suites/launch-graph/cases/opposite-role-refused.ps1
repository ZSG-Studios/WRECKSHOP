param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

$wrong = @($fixture -creplace '\|server$', '|client,server')
Assert-GraphFailure 'wreckshop enables the opposite role client' { Assert-LiveRoleGraphs $root $wrong $client }
