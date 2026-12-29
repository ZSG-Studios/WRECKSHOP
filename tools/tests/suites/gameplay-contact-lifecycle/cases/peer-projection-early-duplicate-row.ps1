param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'early duplicate row' 'one unambiguous original A:1' { $f.Clients.A.PeerRows+= $f.Clients.A.PeerRows[0];Get-ToyPassiveFromPeer $f }
