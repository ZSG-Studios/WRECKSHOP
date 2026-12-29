param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactCueRefusal 'late' 'Outside confirmation window' { $b.Rows[1].tick=1111 }
