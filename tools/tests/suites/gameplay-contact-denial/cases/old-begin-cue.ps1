param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactWitnessRefusal 'old-begin-cue' 'Restored cue mismatch at Host' { param($w) $w.Cues[0].BeginRef='edge-63' }
