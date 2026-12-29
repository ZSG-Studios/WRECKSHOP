param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

$wrong = @($fixture -creplace ',prediction,', ',')
Assert-GraphFailure 'lightyear lacks required feature prediction' { Assert-LiveRoleGraphs $root $wrong $client }
