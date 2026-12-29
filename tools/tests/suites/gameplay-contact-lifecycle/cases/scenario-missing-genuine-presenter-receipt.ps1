param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'missing genuine presenter receipt' 'B capture unavailable' { $toy.Closure.B.receipt=$null }
