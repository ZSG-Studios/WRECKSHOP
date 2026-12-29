param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'boolean alone has no lifetime' 'closed launcher lifetime' { $toy.Closure.Remove('Lifetime');$toy.Closure.Inputs.Evidence.QpcOrder.Domain.VerifiedSameBoot=$true }
