param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReplacementTiming 'header-only' { param($fixture) $fixture.Log = @() } 'headerRead'
'timing-header-only'
