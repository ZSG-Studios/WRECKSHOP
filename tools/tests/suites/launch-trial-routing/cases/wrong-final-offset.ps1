param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
$manifest = New-StageDeclaration $zero
$manifest.trial.finalOffset = [long]56
Assert-Refused 'Gameplay trial stage identity differs from its selected mode.' {
    Assert-LiveTrialStageFields $root $manifest $zero
}
