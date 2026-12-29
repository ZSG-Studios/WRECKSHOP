param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'unchanged witness with native tick increment above 2^53' 'occurrence differs for A:1' {
    $f.Registration.A.SlotTick=9007199254741250UL; $f.Rows[0].tick=9007199254741251UL
    Get-ToyPassiveFromSlot $f
}
