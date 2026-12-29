param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-Refused 'Rejoin BReplacement input does not match confirmed scripted action 3220' {
    Read-ReplacementOffers 3213
}
[pscustomobject]@{Id='before-first-eligible-confirmation'}
