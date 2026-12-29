param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'foreign process' 'capture association differs' { $f.Clients.A.Header.process=$f.Registration.B.Process;Get-ToyPassiveFromPeer $f }
