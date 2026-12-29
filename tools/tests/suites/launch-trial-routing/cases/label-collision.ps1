param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
Assert-Refused 'Gameplay trial run label does not match its mode.' {
    Get-LiveTrialRoute $build 'GameplayZero' '2026-12-29_00-00-00-lookalike-gameplay-zero'
}
