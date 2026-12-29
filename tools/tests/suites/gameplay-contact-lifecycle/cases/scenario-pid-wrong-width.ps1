param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'PID wrong width' 'Original presenter child differs: A:1' { $toy.Closure.Lifetime.Children['A:1'].NativePid=11L }
