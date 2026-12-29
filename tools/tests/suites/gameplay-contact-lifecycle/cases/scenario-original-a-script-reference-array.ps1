param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'original A script reference array' 'exact script binding' { $toy.OriginalA.ScriptSha256=@($toy.OriginalA.ScriptSha256) }
