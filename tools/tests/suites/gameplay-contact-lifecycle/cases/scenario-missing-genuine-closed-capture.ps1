param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'missing genuine closed capture' 'same original closed pair' { $toy.Closure.Remove('CaptureRef') }
