param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$f=New-ToyPeerProjection
$early=Get-ToyPassiveFromPeer $f
$closed=Close-ToyFromPeers $f $early
if($early.ClientB.Participant -cne 'B:1' -or $null -ne $early.ClientB.Script -or
    $early.OriginalPeer.localId -isnot [uint64] -or $early.OriginalPeer.localId -ne 9007199254740993UL -or
    $early.OriginalPeer.localEntity -ne [uint64]::MaxValue -or $early.OriginalPeer.sequence -ne 41UL -or
    $early.OriginalPeer.ConnectedRef -cne 'toy-original-connected-A' -or $early.OriginalA.Fact.tick -ne 695L -or
    $closed.Physical.Authority.Count -ne 52 -or $closed.GuestVerdict -cne 'Missing-Daybreak') {
    throw 'Original Connected association or existing closed verdict changed.'
}
'PASS peer-projection-original-prefix-and-closed-pair'
