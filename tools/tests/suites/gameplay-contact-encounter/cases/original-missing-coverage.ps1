param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactEncounterRefusal 'missing-coverage' 'Missing independent contact encounter evidence: CueCoverageRef' { $b.Evidence.Remove('CueCoverageRef') }
