param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../stage.ps1"

Assert-PinFailure 'Schema' {
    Get-LiveProjectIdentity -MovementRoot $movementRoot -VerifiedFiles $result.Files -Schema 3
}
