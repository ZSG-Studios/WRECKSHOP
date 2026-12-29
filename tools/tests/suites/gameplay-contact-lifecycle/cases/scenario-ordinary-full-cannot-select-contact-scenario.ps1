param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'ordinary Full cannot select contact scenario' 'explicitly reviewed original' { $toy.Selection.Mode='Full' }
