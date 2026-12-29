param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'scope missing the retained original B capture' 'original B:1 capture association' { $toy.Closure.SharedScope.Captures['B:1']='B-replacement' }
