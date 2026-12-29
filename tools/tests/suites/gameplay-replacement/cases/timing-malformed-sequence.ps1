param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReplacementTiming 'malformed-sequence' { param($fixture) $fixture.Host[3] = $fixture.Host[3].Replace('"sequence":3','"sequence":4') } 'headerRead|baselineRead|frameJoined'
'timing-malformed-sequence'
