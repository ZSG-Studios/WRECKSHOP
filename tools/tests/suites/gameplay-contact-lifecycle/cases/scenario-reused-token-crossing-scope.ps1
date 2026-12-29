param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'reused token crossing scope' 'distinct observed Windows QPC scope' { $toy.Closure.SharedScope.ScopeRef='old-scope' }
