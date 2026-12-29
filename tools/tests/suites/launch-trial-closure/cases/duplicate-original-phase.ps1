param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../baselines.ps1"
$baselineContext.phases += @($phaseB)
Assert-ClosureRefusal 'duplicate-original-phase' '*one original role and phase for B*' { Resolve-LiveTrialLauncherBaselines $baselineContext }
