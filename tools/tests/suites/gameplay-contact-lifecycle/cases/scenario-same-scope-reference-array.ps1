param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'same scope reference array' 'distinct observed Windows QPC scope' { $toy.Closure.SharedScope.ScopeRef=@($toy.Closure.Lifetime.ScopeRef) }
