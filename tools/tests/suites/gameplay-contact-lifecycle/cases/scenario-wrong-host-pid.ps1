param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'wrong Host PID' 'Original presenter binding differs: A' { $toy.Closure.A.receipt.binding.host_process=55u }
