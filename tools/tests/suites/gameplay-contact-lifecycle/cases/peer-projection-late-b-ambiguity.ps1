param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'late B ambiguity' 'one unambiguous original B:1' { $f.Clients.B.PeerRows+=@{kind='gamePeerAmbiguous'};Close-ToyFromPeers $f $early }
