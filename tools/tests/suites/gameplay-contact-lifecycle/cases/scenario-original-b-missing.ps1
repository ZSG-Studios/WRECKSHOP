param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'original B missing' 'original Host, A:1 and B:1' { $toy.Closure.Lifetime.Children.Remove('B:1') }
