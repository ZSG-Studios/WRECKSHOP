param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal encounter-caller 'wrapped original Run' 'anchor identity differs: Run' { $c.Anchor.Run=@($c.Anchor.Run);New-LiveContactDenialCallerPlan $c.Plan.Selection $c.Anchor }
