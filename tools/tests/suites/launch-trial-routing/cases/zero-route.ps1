param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
Assert-LiveTrialStageFields $root (New-StageDeclaration $zero) $zero
if ($zero.Feature -cne 'gameplay-trial' -or $zero.ProjectSchema -ne 3 -or $zero.FinalOffset -ne 57) {
    throw 'Wrong zero policy.'
}
