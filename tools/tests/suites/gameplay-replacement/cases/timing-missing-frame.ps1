param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReplacementTiming 'missing-frame' { param($fixture) $fixture.Log = $fixture.Log[0..1] } 'headerRead|baselineRead'
'timing-missing-frame'
