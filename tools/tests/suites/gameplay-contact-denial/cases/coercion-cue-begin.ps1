param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactWitnessRefusal 'coercion-cue-begin' 'Restored cue mismatch at Host' { param($w) $w.Cues[0].BeginRef=$true }
