#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$leg='impaired'
$part=New-SH29Leg $leg $legs[$leg]
$bundle=$part.Bundle
$journal=$bundle.AuthorityCapture.Clone()
$capture=ConvertTo-EV47Capture $part.Projection $part.Manifest $bundle.Origins $leg
Add-EV47TrialSourceFields $capture (Get-EV47TrialRows $journal $leg) $leg
Assert-EV47AppliedMotion $capture $journal $part.References.AppliedMotion $part.Manifest $leg
[pscustomobject]@{ Checked='impaired-applied-motion-uses-selected-callback' }
