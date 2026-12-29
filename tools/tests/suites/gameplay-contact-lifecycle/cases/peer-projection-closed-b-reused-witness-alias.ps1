param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'closed B reused witness alias' 'aliases an original' {
    $f.Clients.B.ConnectedRef='TOY-ORIGINAL-CONNECTED-A';$f.Registration.B.ConnectedRef='TOY-ORIGINAL-CONNECTED-A'
    Close-ToyFromPeers $f $early
}
