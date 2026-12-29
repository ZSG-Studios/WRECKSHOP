param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'same reference substituted elapsed' 'occurrence differs: elapsedNs' { $f.Clients.A.PeerRows[0].elapsedNs=9007199254741251UL;Get-ToyPassiveFromPeer $f }
