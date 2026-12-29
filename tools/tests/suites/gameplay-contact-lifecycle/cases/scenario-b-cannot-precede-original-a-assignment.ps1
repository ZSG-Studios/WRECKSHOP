param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'B cannot precede original A assignment' 'genuine original A assignment' { $toy.OriginalA=$null }
