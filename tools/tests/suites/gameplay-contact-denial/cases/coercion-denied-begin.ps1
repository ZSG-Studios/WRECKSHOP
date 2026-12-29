param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactWitnessRefusal 'coercion-denied-begin' 'External verdicts do not bind distinct begins' { param($w) $w.Evidence.DeniedBeginRef=$true }
