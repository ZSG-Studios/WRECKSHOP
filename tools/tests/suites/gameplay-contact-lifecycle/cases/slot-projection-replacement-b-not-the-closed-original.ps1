param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'replacement B not the closed original' 'presenter association differs' {
    $f.Registration.B.Process=8800L
    Complete-LiveContactDenialScenarioFromSlots $f.Scenario $gate.OriginalA $f.Header $f.Rows $f.Registration $f.Closure
}
