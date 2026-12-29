param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'duplicate PID' 'Original presenter child differs: B:1' { $toy.Closure.Lifetime.Children['B:1'].NativePid=11u }
