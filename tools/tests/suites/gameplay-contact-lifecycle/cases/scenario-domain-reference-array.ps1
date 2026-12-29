param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'domain reference array' 'distinct observed Windows QPC scope' { $toy.Closure.SharedScope.DomainRef=@($toy.Selection.QpcDomainRef) }
