param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'launcher closure reference array' 'original run/session closure' { $toy.Closure.SharedScope.CaptureRef=@($toy.Closure.CaptureRef) }
