param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'original B stream reference array' 'original B:1 capture association' { $toy.Closure.Inputs.Evidence.OriginalLines.B.SourceRef=@($toy.Closure.Inputs.Evidence.OriginalLines.B.SourceRef) }
