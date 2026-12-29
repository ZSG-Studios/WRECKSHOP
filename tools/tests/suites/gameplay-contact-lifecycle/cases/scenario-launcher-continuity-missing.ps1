param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'launcher continuity missing' 'launcher lifetime ContinuityRef' { $toy.Closure.Lifetime.Remove('ContinuityRef') }
