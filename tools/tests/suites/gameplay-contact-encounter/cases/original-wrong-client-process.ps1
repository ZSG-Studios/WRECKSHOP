param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactEncounterRefusal 'wrong-client-process' 'Wrong original recipient' { $b.Clients.B.Header.process=11 }
