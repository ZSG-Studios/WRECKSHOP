param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'B baseline before original slot' 'B baseline precedes its slot' {
    $f.Registration.B.SlotTick=1025L; $f.Rows[1].tick=1025L
    Complete-LiveContactDenialScenarioFromSlots $f.Scenario $gate.OriginalA $f.Header $f.Rows $f.Registration $f.Closure
}
