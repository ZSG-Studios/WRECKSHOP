param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactEncounterRefusal 'wrong-begin' 'External verdicts do not bind distinct begins' { $b.Evidence.RestoredBeginRef='authority:5' }
