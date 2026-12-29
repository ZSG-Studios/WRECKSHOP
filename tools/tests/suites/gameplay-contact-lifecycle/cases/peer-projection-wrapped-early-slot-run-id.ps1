param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'wrapped early slot RunId' 'early original assignment' {
    $snapshot=$early['OriginalA']
    $snapshot['RunId']=@($snapshot['RunId'])
    Close-ToyFromPeers $f $early
}
