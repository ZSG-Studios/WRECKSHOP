param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'aliased B capture' 'aliases an original' {
    $f.Registration.B.Process=$f.Registration.A.Process
    Complete-LiveContactDenialScenarioFromSlots $f.Scenario $gate.OriginalA $f.Header $f.Rows $f.Registration $f.Closure
}
