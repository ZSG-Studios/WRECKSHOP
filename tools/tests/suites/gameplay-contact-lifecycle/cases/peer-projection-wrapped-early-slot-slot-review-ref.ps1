param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'wrapped early slot SlotReviewRef' 'early original assignment' {
    $snapshot=$early['OriginalA']
    $snapshot['SlotReviewRef']=@($snapshot['SlotReviewRef'])
    Close-ToyFromPeers $f $early
}
