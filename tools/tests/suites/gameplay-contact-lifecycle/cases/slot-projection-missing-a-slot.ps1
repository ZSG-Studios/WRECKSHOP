param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'missing A slot' 'exactly one' { Get-LiveContactDenialPassiveRequestFromSlot $f.Scenario $f.Header @() $f.Registration.A }
