param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'same token stale run' 'original run/session closure' { $toy.Closure.SharedScope.Run=80L }
