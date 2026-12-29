. "$PSScriptRoot/../occurrence.ps1"
$extract=$extract.Replace('=900','=1010')
Confirm-FixtureOccurrence 'later extraction' -InsideExtraction $false
