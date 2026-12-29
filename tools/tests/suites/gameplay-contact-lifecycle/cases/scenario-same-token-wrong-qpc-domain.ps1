param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'same token wrong QPC domain' 'distinct observed Windows QPC scope' { $toy.Closure.SharedScope.DomainRef='foreign-domain' }
