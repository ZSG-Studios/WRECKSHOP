param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactCueRefusal 'early' 'Outside confirmation window' { $b.Rows[1].tick=1102 }
