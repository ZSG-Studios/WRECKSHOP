param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'replacement B with same PID' 'original B:1 capture association' { $toy.Closure.Lifetime.Children['B:1'].Participant='B:2' }
