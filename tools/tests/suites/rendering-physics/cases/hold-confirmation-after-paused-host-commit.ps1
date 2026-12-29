. "$PSScriptRoot/../occurrence.ps1"
$native[1].tick=61
$native[2].confirmedTick=61
$extract=$extract.Replace('Some(59)','Some(61)')
$witness.ConfirmedTick=61
$control.ConfirmedTick=61
$control.ClientExtraction.ConfirmedTick=61
Confirm-FixtureOccurrence 'confirmation after paused Host commit' 'Confirmation exceeds pre-hold Host commit'
