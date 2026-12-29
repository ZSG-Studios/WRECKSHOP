param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'swapped captures' 'original A:1 capture association' { $c=$toy.Closure.Lifetime.Children;$c['A:1'].Process=12L;$c['B:1'].Process=11L }
