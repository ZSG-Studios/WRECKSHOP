param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'missing explicit owner release' 'OwnerReleaseRef' { $toy.Selection.Remove('OwnerReleaseRef') }
