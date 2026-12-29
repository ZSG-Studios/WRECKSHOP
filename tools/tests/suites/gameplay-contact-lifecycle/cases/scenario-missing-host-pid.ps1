param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'missing Host PID' 'Original presenter child differs: Host' { $toy.Closure.Lifetime.Children.Host.Remove('NativePid') }
