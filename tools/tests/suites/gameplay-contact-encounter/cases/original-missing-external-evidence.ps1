param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactEncounterRefusal 'missing-external-evidence' 'Missing independent contact encounter evidence\.' { $b.Remove('Evidence') }
