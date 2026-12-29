param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'missing independent ref' 'Connected reference differs' { $f.Registration.A.Remove('ConnectedRef');Get-ToyPassiveFromPeer $f }
