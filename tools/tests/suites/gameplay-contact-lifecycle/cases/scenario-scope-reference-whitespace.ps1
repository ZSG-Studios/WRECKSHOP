param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'scope reference whitespace' 'distinct observed Windows QPC scope' { $toy.Closure.SharedScope.ScopeRef=' ' }
