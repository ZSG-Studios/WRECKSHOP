param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactEncounterRefusal 'shifted-B-cue-line' 'Original cue line differs for B' { $b.Clients.B.Rows[1].line=7;$b.Clients.B.Rows[2].line=8 }
