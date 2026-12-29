param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'launcher closure does not match' 'original run/session closure' { $toy.Closure.Lifetime.CaptureRef='different-closure' }
