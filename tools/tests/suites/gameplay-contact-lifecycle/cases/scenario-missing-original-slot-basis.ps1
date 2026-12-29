param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'missing original slot basis' 'SlotReviewRef' { $toy.Selection.Remove('SlotReviewRef') }
