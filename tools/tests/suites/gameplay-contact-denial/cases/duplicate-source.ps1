param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactWitnessRefusal 'duplicate-source' 'Restored cue mismatch at B:1' { param($w) $w.Cues[2].SourceRef=$w.Cues[1].SourceRef }
