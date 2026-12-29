param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'wrapped local entity' 'Invalid original Connected localEntity' { $f.Clients.A.PeerRows[0].localEntity=@([uint64]::MaxValue);Get-ToyPassiveFromPeer $f }
