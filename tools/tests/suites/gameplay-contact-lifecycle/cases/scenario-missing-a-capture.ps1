param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'missing A capture' 'original A:1 capture association' { $toy.Closure.Lifetime.Children['A:1'].Remove('Process') }
