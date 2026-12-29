param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../baselines.ps1"
$baselineContext.mode = 'Full'
Assert-ClosureRefusal 'ordinary-mode-has-no-selected-baselines' '*closed gameplay trial*' { Resolve-LiveTrialLauncherBaselines $baselineContext }
