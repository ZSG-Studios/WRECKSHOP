param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'missing approved original startup' 'StartupRef' { $toy.Selection.Remove('StartupRef') }
