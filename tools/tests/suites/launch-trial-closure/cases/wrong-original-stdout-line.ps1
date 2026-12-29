param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../baselines.ps1"
$phaseB.line = 1
Assert-ClosureRefusal 'wrong-original-stdout-line' '*differs from the original stdout for B*' { Resolve-LiveTrialLauncherBaselines $baselineContext }
