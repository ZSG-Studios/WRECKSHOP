param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'child capture reference array' 'original A:1 capture association' { $toy.Closure.Lifetime.Children['A:1'].CaptureRef=@($toy.Closure.Lifetime.Children['A:1'].CaptureRef) }
