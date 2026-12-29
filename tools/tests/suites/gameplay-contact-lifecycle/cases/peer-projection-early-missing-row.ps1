param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'early missing row' 'one unambiguous original A:1' { $f.Clients.A.PeerRows=@();Get-ToyPassiveFromPeer $f }
