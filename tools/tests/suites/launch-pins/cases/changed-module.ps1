param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../stage.ps1"

$moduleCopy = Join-Path $stageRoot "movement/$module"
try {
    Write-Fixture $moduleCopy 'changed module'
    Assert-PinFailure 'Staged input differs' { Get-LivePinStage $fixture $manifestPath $roles }
} finally {
    Write-Fixture $moduleCopy "fixture $module"
}
