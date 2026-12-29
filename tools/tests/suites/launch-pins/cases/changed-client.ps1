param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../stage.ps1"

try {
    Write-Fixture $roles.client 'changed client'
    Assert-PinFailure 'Built client artifact differs' { Get-LivePinStage $fixture $manifestPath $roles }
} finally {
    Write-Fixture $roles.client 'fixture-client'
}
