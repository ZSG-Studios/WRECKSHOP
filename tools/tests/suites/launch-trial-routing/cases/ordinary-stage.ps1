param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
Assert-LiveTrialStageFields $root @{ programs = @() } $null
