param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Refuse-Qpc inactive-A-baseline 'Unavailable original installed baseline view: A' {$card.A.Baseline.ViewInstalled=$false}
