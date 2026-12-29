param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactWitnessRefusal 'missing-final' 'Missing authority tick +110' { param($w) $w.Authority=$w.Authority[0..50] }
