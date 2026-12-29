param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'adjacent wide remote ID' 'Host slot remoteId' { $f.Rows[0].remoteId=9007199254740992UL;Get-ToyPassiveFromPeer $f }
