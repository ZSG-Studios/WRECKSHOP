param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactEncounterRefusal 'shifted-B-baseline-line' 'Original baseline line differs for B' { $b.Clients.B.Rows[0].line=3 }
