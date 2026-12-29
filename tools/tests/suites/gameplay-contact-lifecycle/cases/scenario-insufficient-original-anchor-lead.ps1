param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'insufficient original anchor lead' '300-tick' { $toy.Anchor.ObservedTick=701L }
