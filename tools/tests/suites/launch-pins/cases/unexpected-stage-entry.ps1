param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../stage.ps1"

Write-Fixture (Join-Path $stageRoot 'blank/extra.txt') 'unexpected'
Assert-PinFailure 'Unexpected staged contents' { Get-LivePinStage $fixture $manifestPath $roles }
