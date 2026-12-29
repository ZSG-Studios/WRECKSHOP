param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'missing actual shared scope' 'separate observed Windows scope' { $toy.Closure.Remove('SharedScope') }
