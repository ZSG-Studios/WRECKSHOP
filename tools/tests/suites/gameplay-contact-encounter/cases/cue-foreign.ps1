param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactCueRefusal 'foreign' 'Wrong original recipient' { $b.Header.process=11 }
