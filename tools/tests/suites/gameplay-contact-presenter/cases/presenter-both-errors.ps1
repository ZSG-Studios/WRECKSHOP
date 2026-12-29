param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Refuse-Presenter both-errors 'A run failed: A-error / B run failed: B-error / B capture unavailable' {$case.A.result=@{Err='A-error'};$case.B.result=@{Err='B-error'};$case.B.receipt=$null}
