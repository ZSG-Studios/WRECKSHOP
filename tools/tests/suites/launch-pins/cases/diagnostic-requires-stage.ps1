param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../stage.ps1"

Assert-PinFailure 'requires verified stage files' {
    Get-LiveProjectIdentity -MovementRoot $movementRoot -Schema 2
}
