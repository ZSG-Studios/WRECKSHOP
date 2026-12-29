param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactCueRefusal 'missing' 'Incomplete delivery' { $b.Rows=$b.Rows[0,1,3] }
