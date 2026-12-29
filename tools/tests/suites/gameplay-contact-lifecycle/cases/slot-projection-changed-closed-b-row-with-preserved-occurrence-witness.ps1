param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'changed closed B row with preserved occurrence witness' 'occurrence differs for B:1' {
    $f.Rows[1].tick=696L
    Complete-LiveContactDenialScenarioFromSlots $f.Scenario $gate.OriginalA $f.Header $f.Rows $f.Registration $f.Closure
}
