param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactWitnessRefusal 'hold-repeat' 'Physical mismatch at +64' { param($w) $w.Authority[5].Edge='begin' }
