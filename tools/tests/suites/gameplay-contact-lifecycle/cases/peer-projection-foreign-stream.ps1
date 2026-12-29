param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'foreign stream' 'capture association differs' { $f.Clients.A.CaptureRef=$f.Clients.B.CaptureRef;Get-ToyPassiveFromPeer $f }
