param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'native Host startup missing' 'original Host StartRef' { $toy.Closure.Lifetime.Children.Host.Remove('StartRef') }
