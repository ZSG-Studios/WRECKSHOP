param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'cross-domain presenter' 'Original presenter binding differs' { $toy.Closure.B.receipt.binding.windows_instance=100UL }
