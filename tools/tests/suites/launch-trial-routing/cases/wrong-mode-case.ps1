param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
Assert-Refused 'Unknown gameplay trial mode.' {
    Get-LiveTrialRoute $build 'gameplayzero' '2026-12-29_00-00-00-gameplay-zero'
}
