param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactWitnessRefusal 'coercion-cue-role' 'Restored cue mismatch at Host' { param($w) $w.Cues[0].Role=$true }
