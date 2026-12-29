param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'early A replaced Host slot' 'slot witness occurrence differs for A:1' { $f.Rows[0].sequence=9007199254740992UL;Get-ToyPassiveFromPeer $f }
