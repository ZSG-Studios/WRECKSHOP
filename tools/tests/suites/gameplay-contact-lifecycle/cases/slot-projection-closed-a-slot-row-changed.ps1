param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'closed A slot row changed' 'original A slot fact changed' {
    $f.Registration.A.SlotSequence=9007199254740992UL
    $f.Rows[0].sequence=9007199254740992UL
    Complete-LiveContactDenialScenarioFromSlots $f.Scenario $gate.OriginalA $f.Header $f.Rows $f.Registration $f.Closure
}
