param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactWitnessRefusal 'exit-early' 'Physical mismatch at +81' { param($w) $w.Authority[22].Edge='exit' }
