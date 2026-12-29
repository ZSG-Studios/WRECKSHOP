param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'changed closed A row with preserved occurrence witness' 'occurrence differs for A:1' {
    $f.Rows[0].sequence=9007199254740992UL
    Complete-LiveContactDenialScenarioFromSlots $f.Scenario $gate.OriginalA $f.Header $f.Rows $f.Registration $f.Closure
}
