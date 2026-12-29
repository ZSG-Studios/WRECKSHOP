param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'negative independently retained tick' 'occurrence differs for A:1' { $f.Registration.A.SlotTick=-1L;Get-ToyPassiveFromSlot $f }
