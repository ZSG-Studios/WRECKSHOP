param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'retained QPC domain wrong Host' 'distinct observed Windows QPC scope' { $toy.Closure.Inputs.Evidence.QpcOrder.Domain.HostProcess=19L }
