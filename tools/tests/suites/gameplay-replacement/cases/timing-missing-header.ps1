param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReplacementTiming 'missing-header' { param($fixture) $fixture.ClientHeader = @() } ''
'timing-missing-header'
