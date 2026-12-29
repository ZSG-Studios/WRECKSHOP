param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'missing remote ID' 'Host slot remoteId' { $f.Rows[0].Remove('remoteId');Get-ToyPassiveFromPeer $f }
