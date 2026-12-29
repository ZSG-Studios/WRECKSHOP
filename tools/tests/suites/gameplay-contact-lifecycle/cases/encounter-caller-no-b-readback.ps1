param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal encounter-caller 'no B readback' 'Both original completed' { Complete-LiveContactDenialCaller $c.Plan $early $c.Closed $c.F.Closure.A $null }
