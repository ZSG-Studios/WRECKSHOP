param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactWitnessRefusal 'missing-denied-read' 'Missing external DeniedReadRef' { param($w) $w.Evidence.Remove('DeniedReadRef') }
