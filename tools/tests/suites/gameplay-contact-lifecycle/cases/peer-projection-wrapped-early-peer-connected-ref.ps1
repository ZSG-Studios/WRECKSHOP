param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'wrapped early peer ConnectedRef' 'Closed Connected pair' {
    $snapshot=$early['OriginalPeer']
    $snapshot['ConnectedRef']=@($snapshot['ConnectedRef'])
    Close-ToyFromPeers $f $early
}
