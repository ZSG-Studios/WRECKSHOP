param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactWitnessRefusal 'coercion-authority-owner' 'Physical mismatch at +59' { param($w) $w.Authority[0].Owner=$true }
