param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactWitnessRefusal 'coercion-restored-begin' 'External verdicts do not bind distinct begins' { param($w) $w.Evidence.RestoredBeginRef=$true }
