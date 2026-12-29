param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'early ambiguous alone' 'one unambiguous original A:1' { $f.Clients.A.PeerRows[0].kind='gamePeerAmbiguous';Get-ToyPassiveFromPeer $f }
