param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../baselines.ps1"
$mode = 'GameplayImpaired'
$baselineContext.mode = $mode
$baselines = Resolve-LiveTrialLauncherBaselines $baselineContext
if ($baselines.A.Record.identity -ne 9 -or $baselines.A.Phase.line -ne 2 -or $baselines.A.Header.process -ne 9 -or
    $baselines.B.Record.identity -ne 10 -or $baselines.B.Phase.tick -ne 105 -or $baselines.B.Header.process -ne 10) {
    throw "Unexpected original paired $mode baselines."
}
$baselineBundle.Launcher = (ConvertTo-Json -InputObject @{Baselines=$baselines} -Depth 10 -Compress) | ConvertFrom-Json -AsHashtable
Assert-SH32Baselines $baselineBundle @{Body=22}
"PASS $mode-original-baselines"
