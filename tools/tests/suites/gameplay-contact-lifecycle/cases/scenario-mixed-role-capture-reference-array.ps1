param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'mixed role capture reference array' 'original B:1 capture association' { $toy.Closure.SharedScope.Captures['B:1']=@($toy.Closure.Lifetime.Children['B:1'].CaptureRef,'foreign-stream') }
