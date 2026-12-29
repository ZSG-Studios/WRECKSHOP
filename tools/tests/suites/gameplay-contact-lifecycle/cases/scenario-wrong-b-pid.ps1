param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'wrong B PID' 'Unavailable original slot or stream binding: B' { $toy.Closure.Lifetime.Children['B:1'].NativePid=99u }
