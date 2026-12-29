. "$PSScriptRoot/../occurrence.ps1"
$extract=$extract.Replace('(77)','(78)')
Confirm-FixtureOccurrence 'different extraction key' 'Unmatched native extraction'
