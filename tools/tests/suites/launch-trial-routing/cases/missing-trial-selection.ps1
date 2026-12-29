param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
Assert-Refused 'A gameplay trial stage requires explicit trial mode.' {
    Assert-LiveTrialStageFields $root (New-StageDeclaration $zero) $null
}
