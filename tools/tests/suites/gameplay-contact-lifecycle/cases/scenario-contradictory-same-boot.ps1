param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'contradictory same boot' 'contradictory same-boot evidence' { $toy.Closure.Inputs.Evidence.QpcOrder.Domain.VerifiedSameBoot=$false }
