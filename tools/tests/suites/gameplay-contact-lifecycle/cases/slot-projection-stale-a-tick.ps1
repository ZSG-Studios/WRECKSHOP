param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'stale A tick' 'match original A:1' { $f.Rows[0].tick=1L;Get-ToyPassiveFromSlot $f }
