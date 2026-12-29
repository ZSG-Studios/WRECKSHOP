param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactEncounterRefusal 'missing-host-stop' 'Contact authority terminal Host row differs' { $b.Journal.Rows[-1].kind='missing' }
