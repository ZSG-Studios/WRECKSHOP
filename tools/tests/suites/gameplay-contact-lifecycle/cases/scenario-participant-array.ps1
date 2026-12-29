param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'participant array' 'original B:1 capture association' { $toy.Closure.Lifetime.Children['B:1'].Participant=@('B:1') }
