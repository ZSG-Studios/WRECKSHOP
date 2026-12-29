param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'same reference substituted sequence' 'occurrence differs: sequence' { $f.Clients.A.PeerRows[0].sequence=42L;Get-ToyPassiveFromPeer $f }
