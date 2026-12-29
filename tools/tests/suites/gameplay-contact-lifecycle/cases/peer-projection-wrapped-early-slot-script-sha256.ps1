param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'wrapped early slot ScriptSha256' 'early original assignment' {
    $snapshot=$early['OriginalA']
    $snapshot['ScriptSha256']=@($snapshot['ScriptSha256'])
    Close-ToyFromPeers $f $early
}
