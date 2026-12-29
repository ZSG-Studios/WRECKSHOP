param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'late A ambiguity' 'one unambiguous original A:1' { $f.Clients.A.PeerRows+=@{kind='gamePeerAmbiguous'};Close-ToyFromPeers $f $early }
