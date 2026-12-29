param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'text tick' 'gamePlayerSlot tick' { $f.Rows[0].tick='695';Get-ToyPassiveFromSlot $f }
