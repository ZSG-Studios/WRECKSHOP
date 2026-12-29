param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-Refused 'Rejoin BReplacement input does not match confirmed scripted action 3220' {
    Read-ReplacementOffers 3220
}
[pscustomobject]@{Id='confirmed-at-target'}
