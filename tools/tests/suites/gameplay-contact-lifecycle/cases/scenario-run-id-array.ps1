param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'run ID array' 'original run/session closure' { $toy.Closure.Lifetime.RunId=@($toy.Selection.RunId) }
