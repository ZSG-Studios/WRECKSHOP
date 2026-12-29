param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactWitnessRefusal 'coercion-authority-edge' 'Physical mismatch at +82' { param($w) $w.Authority[23].Edge=$true }
