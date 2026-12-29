param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal encounter-caller 'B substituted for A' 'capture association differs' { $c.Prefix.Client=$c.F.Clients.B;Get-LiveContactDenialCallerPassiveB $c.Plan $c.Prefix }
