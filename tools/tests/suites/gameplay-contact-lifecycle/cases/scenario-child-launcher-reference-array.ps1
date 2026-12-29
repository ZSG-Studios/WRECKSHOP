param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'child launcher reference array' 'original A:1 capture association' { $toy.Closure.Lifetime.Children['A:1'].LauncherRef=@($toy.Closure.Lifetime.LauncherRef) }
