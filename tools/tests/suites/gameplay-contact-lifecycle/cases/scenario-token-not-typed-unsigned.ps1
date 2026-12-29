param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'token not typed unsigned' 'original instance token' { $toy.Closure.SharedScope.WindowsInstance=99L }
