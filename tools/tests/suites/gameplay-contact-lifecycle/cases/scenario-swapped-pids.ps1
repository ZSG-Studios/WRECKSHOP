param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'swapped PIDs' 'Unavailable original slot or stream binding: A' { $c=$toy.Closure.Lifetime.Children;$c['A:1'].NativePid=12u;$c['B:1'].NativePid=11u }
