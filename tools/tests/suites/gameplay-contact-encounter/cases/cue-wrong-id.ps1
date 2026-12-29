param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactCueRefusal 'wrong-id' 'Wrong delivery' { $b.Rows[2].id='52' }
