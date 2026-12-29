param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactWitnessRefusal 'coercion-cue-body' 'Restored cue mismatch at Host' { param($w) $w.Cues[0].BodyId=$true }
