param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'substituted A script' 'exact script binding' { $toy.OriginalA.ScriptSha256='A'*64 }
