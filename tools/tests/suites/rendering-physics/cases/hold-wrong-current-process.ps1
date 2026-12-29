. "$PSScriptRoot/../occurrence.ps1"
$native[0].process=8
Confirm-FixtureOccurrence 'wrong current process' 'Capture identity mismatch'
