param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Refuse-Presenter failed-run 'A run failed: drain / B capture unavailable' {$case.A.result=@{Err='drain'};$case.B.receipt=$null}
