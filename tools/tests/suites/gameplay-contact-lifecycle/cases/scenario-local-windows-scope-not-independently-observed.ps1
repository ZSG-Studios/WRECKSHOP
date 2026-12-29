param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'local Windows scope not independently observed' 'distinct observed Windows QPC scope' { $toy.Closure.SharedScope.ObservationRef=$toy.Closure.Lifetime.ReviewRef }
