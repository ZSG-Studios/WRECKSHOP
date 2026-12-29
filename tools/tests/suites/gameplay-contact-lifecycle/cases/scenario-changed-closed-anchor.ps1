param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'changed closed anchor' 'same original closed pair' { $toy.Closure.Inputs=@{}+$toy.Closure.Inputs;$toy.Closure.Inputs.Anchor=@{}+$toy.Closure.Inputs.Anchor;$toy.Closure.Inputs.Anchor.AnchorTick=1001L }
