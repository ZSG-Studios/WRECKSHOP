param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
$manifest = New-StageDeclaration $zero
$manifest.programs[0].workspacePath = '.data/build/live/client/wreckshop.exe'
Assert-Refused 'Gameplay trial client must use its published role path.' {
    Assert-LiveTrialStageFields $root $manifest $zero
}
