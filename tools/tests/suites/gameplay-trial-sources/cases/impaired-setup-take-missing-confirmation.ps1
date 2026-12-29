#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$leg='impaired'
$part=New-SH29Leg $leg $legs[$leg]
$bundle=$part.Bundle
$client=$bundle.ClientA.Clone()
$client.Lines=$bundle.ClientA.Lines.Clone()
$client.Lines[0]=''
Expect-SH29Failure 'Unexpected setup Take in scored A source' {
    Get-RP35ScoredClient $client $bundle.SegmentAnchorTick
}
[pscustomobject]@{ Checked='impaired-setup-take-missing-confirmation' }
