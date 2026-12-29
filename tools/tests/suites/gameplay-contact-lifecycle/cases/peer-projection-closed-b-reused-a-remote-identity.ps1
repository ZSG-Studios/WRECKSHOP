param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'closed B reused A remote identity' 'aliases an original' {
    $f.Clients.B.PeerRows[0].localId=9007199254740993UL
    $f.Registration.B.ConnectedLocalId=9007199254740993UL
    $f.Rows[1].remoteId=9007199254740993UL
    Close-ToyFromPeers $f $early
}
