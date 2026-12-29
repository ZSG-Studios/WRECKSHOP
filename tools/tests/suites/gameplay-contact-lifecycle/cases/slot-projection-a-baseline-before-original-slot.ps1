param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'A baseline before original slot' 'A baseline precedes its slot' {
    $f.Registration.A.SlotTick=696L; $f.Rows[0].tick=696L
    $f.Registration.B.SlotTick=697L; $f.Rows[1].tick=697L
    $gate=Get-ToyPassiveFromSlot $f
    Complete-LiveContactDenialScenarioFromSlots $f.Scenario $gate.OriginalA $f.Header $f.Rows $f.Registration $f.Closure
}
