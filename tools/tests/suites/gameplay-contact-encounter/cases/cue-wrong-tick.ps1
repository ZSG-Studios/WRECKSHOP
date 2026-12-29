param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactCueRefusal 'wrong-tick' 'Wrong delivery' { $b.Rows[2].tick=1104 }
