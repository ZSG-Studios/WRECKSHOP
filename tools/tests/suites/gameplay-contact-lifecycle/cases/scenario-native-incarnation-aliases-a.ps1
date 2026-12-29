param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'native incarnation aliases A' 'incarnations and captures must be distinct' { $toy.Closure.Lifetime.Children['B:1'].IncarnationRef=$toy.Closure.Lifetime.Children['A:1'].IncarnationRef }
