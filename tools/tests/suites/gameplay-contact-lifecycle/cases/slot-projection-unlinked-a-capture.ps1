param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'unlinked A capture' 'match original A:1' { $f.Registration.A.Remove('Peer');Get-ToyPassiveFromSlot $f }
