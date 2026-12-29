param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../baselines.ps1"
$traceB = Join-Path $scratch $recordB.trace
$traceA = Join-Path $scratch $baselineContext.children[0].record.trace
[IO.File]::WriteAllText($traceB,[IO.File]::ReadAllText($traceA))
Assert-ClosureRefusal 'wrong-original-capture-header' '*capture identity differs for B*' { Resolve-LiveTrialLauncherBaselines $baselineContext }
