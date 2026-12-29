param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactEncounterRefusal 'missing-B-final' 'Incomplete delivery' { $b.Clients.B.Rows=$b.Clients.B.Rows[0..2] }
