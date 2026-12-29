param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'different launcher owner' 'original B:1 capture association' { $toy.Closure.Lifetime.Children['B:1'].LauncherRef='other-launcher' }
