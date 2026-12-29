param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'original B drain missing' 'original B:1 DrainRef' { $toy.Closure.Lifetime.Children['B:1'].Remove('DrainRef') }
