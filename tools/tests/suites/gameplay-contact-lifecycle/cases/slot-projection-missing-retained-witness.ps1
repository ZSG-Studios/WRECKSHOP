param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'missing retained witness' 'SlotWitnessRef' { $f.Registration.A.Remove('SlotWitnessRef');Get-ToyPassiveFromSlot $f }
