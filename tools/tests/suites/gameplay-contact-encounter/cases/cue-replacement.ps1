param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactCueRefusal 'replacement' 'Wrong original recipient' { $f.Binding.Roles.B.Attempt=2 }
