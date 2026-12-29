param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReplacementTiming 'accepted' { param($fixture)  } 'headerRead|baselineRead|frameJoined'
'timing-accepted'
