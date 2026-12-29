param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'narrowed local ID' 'Invalid original Connected localId' { $f.Clients.A.PeerRows[0].localId=[uint32]1;Get-ToyPassiveFromPeer $f }
