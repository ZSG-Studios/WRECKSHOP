. "$PSScriptRoot/../occurrence.ps1"
$extract=$extract.Replace('screen=Movement','screen=Blank')
Confirm-FixtureOccurrence 'wrong extraction screen' 'Unmatched native extraction'
