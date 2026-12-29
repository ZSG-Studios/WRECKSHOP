param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../authority.ps1" -Leg 'zero'
$records[2].exit='0'
Assert-ClosureRefusal 'untyped-recipient-exit' '*all three owned clean exits*' { Resolve-LiveTrialLauncherClosure $context $required }
