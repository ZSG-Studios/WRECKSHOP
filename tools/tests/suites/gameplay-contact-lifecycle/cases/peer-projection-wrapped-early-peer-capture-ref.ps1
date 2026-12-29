param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'wrapped early peer CaptureRef' 'Closed Connected pair' {
    $snapshot=$early['OriginalPeer']
    $snapshot['CaptureRef']=@($snapshot['CaptureRef'])
    Close-ToyFromPeers $f $early
}
