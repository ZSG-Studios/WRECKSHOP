param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'missing independently retained tick' 'occurrence differs for A:1' { $f.Registration.A.Remove('SlotTick');Get-ToyPassiveFromSlot $f }
