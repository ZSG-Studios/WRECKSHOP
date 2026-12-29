param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../baselines.ps1"
$recordB.attempt = 2
Assert-ClosureRefusal 'replacement-attempt' '*registration differs for B*' { Resolve-LiveTrialLauncherBaselines $baselineContext }
