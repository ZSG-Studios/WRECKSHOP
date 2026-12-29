param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'missing independently retained sequence' 'occurrence differs for A:1' { $f.Registration.A.Remove('SlotSequence');Get-ToyPassiveFromSlot $f }
