param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'single Host capture map array' 'original Host capture association' { $toy.Closure.SharedScope.Captures.Host=@($toy.Anchor.HostObservationRef) }
