param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'wrapped early slot Player' 'early original assignment' {
    $snapshot=$early['OriginalA']
    $snapshot['Player']=@($snapshot['Player'])
    Close-ToyFromPeers $f $early
}
