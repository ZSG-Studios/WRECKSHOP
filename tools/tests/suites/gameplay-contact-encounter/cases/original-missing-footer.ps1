param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactEncounterRefusal 'missing-footer' 'Contact authority journal is not complete' { $b.Journal.Remove('Footer') }
