param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-Refused 'Rejoin BReplacement input inventory differs' { Read-ReplacementOffers 3214 -OmitMove }
[pscustomobject]@{Id='missing-replacement-motion'}
