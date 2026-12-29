param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'unchanged witness with native sequence 40 to 41' 'occurrence differs for A:1' {
    $f.Registration.A.SlotSequence=40L; $f.Rows[0].sequence=41L
    Get-ToyPassiveFromSlot $f
}
