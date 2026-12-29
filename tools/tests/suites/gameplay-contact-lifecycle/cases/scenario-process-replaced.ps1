param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'process replaced' 'original B:1 capture association' { $toy.Closure.Lifetime.Children['B:1'].Process=42L }
