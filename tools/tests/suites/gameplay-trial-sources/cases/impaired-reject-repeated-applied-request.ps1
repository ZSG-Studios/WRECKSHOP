#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$leg='impaired'
$part=New-SH29Leg $leg $legs[$leg]
$bundle=$part.Bundle
$journal=$bundle.AuthorityCapture.Clone()
$capture=ConvertTo-EV47Capture $part.Projection $part.Manifest $bundle.Origins $leg
Add-EV47TrialSourceFields $capture (Get-EV47TrialRows $journal $leg) $leg
# Keep the witnessed ordinal count while substituting the first request for the second.
$effects=@($journal | Where-Object kind -CEQ 'appliedLaneInput')
$duplicate=$effects[0].Clone()
$duplicate.sequence=$effects[1].sequence
$journal[[array]::IndexOf($journal,$effects[1])]=$duplicate
Expect-SH29Failure "$leg repeated applied motion request" {
    Assert-EV47AppliedMotion $capture $journal $part.References.AppliedMotion $part.Manifest $leg
}
[pscustomobject]@{ Checked='impaired-reject-repeated-applied-request' }
