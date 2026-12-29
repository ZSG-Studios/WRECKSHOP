param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'zero observed token' 'original instance token' { $toy.Closure.SharedScope.WindowsInstance=0UL }
