param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../authority.ps1" -Leg 'zero'
$context.active.B=@{}
Assert-ClosureRefusal 'live-recipient' '*all three owned clean exits*' { Resolve-LiveTrialLauncherClosure $context $required }
