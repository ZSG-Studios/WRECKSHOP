param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactWitnessRefusal 'coercion-authority-body' 'Physical mismatch at +59' { param($w) $w.Authority[0].BodyId=$true }
