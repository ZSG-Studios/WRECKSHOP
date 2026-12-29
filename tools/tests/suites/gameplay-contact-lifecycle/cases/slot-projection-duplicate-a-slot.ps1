param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'duplicate A slot' 'exactly one' { Get-LiveContactDenialPassiveRequestFromSlot $f.Scenario $f.Header @($f.Rows[0],$f.Rows[0]) $f.Registration.A }
