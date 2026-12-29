param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
$manifest = New-StageDeclaration $zero
$manifest.programs[2] = $manifest.programs[1]
Assert-Refused 'Gameplay trial server must use its published role path.' {
    Assert-LiveTrialStageFields $root $manifest $zero
}
