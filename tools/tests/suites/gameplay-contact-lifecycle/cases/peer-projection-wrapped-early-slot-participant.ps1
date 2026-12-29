param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'wrapped early slot Participant' 'early original assignment' {
    $snapshot=$early['OriginalA']
    $snapshot['Participant']=@($snapshot['Participant'])
    Close-ToyFromPeers $f $early
}
