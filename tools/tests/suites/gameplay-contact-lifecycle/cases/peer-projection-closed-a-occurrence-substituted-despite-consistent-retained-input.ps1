param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'closed A occurrence substituted despite consistent retained input' 'Closed original A Connected occurrence changed: sequence' {
    $f.Clients.A.PeerRows[0].sequence=42L;$f.Registration.A.ConnectedSequence=42L;Close-ToyFromPeers $f $early
}
