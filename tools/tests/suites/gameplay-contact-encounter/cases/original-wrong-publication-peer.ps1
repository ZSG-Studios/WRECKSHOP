param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactEncounterRefusal 'wrong-publication-peer' 'Expected one recipient publication' { $b.Journal.Rows[47].peer=21 }
