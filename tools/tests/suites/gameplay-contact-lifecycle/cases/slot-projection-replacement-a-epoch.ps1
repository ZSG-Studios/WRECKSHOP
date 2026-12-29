param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'replacement A epoch' 'match original A:1' { $f.Rows[0].epoch++;Get-ToyPassiveFromSlot $f }
