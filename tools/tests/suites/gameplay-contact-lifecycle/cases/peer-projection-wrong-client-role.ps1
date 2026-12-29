param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'wrong client role' 'capture header differs' { $f.Clients.A.Header.role='authority';Get-ToyPassiveFromPeer $f }
