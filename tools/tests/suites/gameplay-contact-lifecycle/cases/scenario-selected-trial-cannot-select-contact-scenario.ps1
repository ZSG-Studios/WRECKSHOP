param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'selected trial cannot select contact scenario' 'explicitly reviewed original' { $toy.Selection.Mode='GameplayZero' }
