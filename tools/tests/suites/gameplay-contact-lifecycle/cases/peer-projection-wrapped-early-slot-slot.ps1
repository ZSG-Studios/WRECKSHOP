param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'wrapped early slot Slot' 'early original assignment' {
    $snapshot=$early['OriginalA']
    $snapshot['Slot']=@($snapshot['Slot'])
    Close-ToyFromPeers $f $early
}
