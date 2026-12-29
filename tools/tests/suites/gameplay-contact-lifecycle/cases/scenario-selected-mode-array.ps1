param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'selected mode array' 'explicitly reviewed original' { $toy.Selection.Mode=@('ContactDenial') }
