param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'wrapped early slot Process' 'early original assignment' {
    $snapshot=$early['OriginalA']
    $snapshot['Process']=@($snapshot['Process'])
    Close-ToyFromPeers $f $early
}
