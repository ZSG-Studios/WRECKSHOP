#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$leg='impaired'
$part=New-SH29Leg $leg $legs[$leg]
$bundle=$part.Bundle
$client=$bundle.ClientA.Clone()
$client.Lines=$bundle.ClientA.Lines.Clone()
$client.Lines[2]=$client.Lines[2].Replace('refusal=None','refusal=Some("NotOwner")')
Expect-SH29Failure 'Setup Take lacks successful on-target settlement' {
    Get-RP35ScoredClient $client $bundle.SegmentAnchorTick
}
[pscustomobject]@{ Checked='impaired-setup-take-refused' }
