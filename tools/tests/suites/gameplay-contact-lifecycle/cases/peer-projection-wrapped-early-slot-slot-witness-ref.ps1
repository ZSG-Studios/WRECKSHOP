param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'wrapped early slot SlotWitnessRef' 'early original assignment' {
    $snapshot=$early['OriginalA']
    $snapshot['SlotWitnessRef']=@($snapshot['SlotWitnessRef'])
    Close-ToyFromPeers $f $early
}
