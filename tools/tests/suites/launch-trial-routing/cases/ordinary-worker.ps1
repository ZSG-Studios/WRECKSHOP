param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
$manifest = New-StageDeclaration $zero
$manifest.programs[2].workspacePath = '.data/build/live/server/wreckshop-worker.exe'
Assert-Refused 'Gameplay trial worker must use its published role path.' {
    Assert-LiveTrialStageFields $root $manifest $zero
}
