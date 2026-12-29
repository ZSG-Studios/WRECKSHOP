param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactWitnessRefusal 'missing-recipient' 'Expected one commit and two confirmed deliveries' { param($w) $w.Cues=$w.Cues[0..1] }
