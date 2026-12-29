param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'cross session' 'capture association differs' { $f.Clients.A.Header.sessionId++;Get-ToyPassiveFromPeer $f }
