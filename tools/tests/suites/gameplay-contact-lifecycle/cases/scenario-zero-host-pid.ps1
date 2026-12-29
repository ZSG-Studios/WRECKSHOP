param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'zero Host PID' 'Original presenter child differs: Host' { $toy.Closure.Lifetime.Children.Host.NativePid=0u }
