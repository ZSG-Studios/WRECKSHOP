param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactCueRefusal 'wrong-publication' 'Wrong publication' { $rows[5].id=52 }
