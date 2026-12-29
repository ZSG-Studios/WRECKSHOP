param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'original Host reference array' 'same original closed pair' { $toy.Closure.Inputs.Anchor=@{}+$toy.Closure.Inputs.Anchor;$toy.Closure.Inputs.Anchor.HostObservationRef=@($toy.Anchor.HostObservationRef) }
