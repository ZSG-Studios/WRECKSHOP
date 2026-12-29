param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
Assert-Refused 'Gameplay trial stage identity differs from its selected mode.' {
    Assert-LiveTrialStageFields $root (New-StageDeclaration $zero) $impaired
}
