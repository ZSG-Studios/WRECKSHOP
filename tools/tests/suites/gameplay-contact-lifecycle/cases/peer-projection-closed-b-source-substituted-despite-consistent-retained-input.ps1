param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'closed B source substituted despite consistent retained input' 'original presenter capture references' {
    $f.Clients.B.CaptureRef='toy-replacement-b';$f.Registration.B.ClientCaptureRef='toy-replacement-b';Close-ToyFromPeers $f $early
}
