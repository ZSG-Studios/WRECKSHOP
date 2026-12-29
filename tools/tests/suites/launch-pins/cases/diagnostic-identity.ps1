param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../stage.ps1"

$schema2 = 'AB46051E766345B6205ED2A9D3FEB37F6CC4C7961348AE29E565315EE8389995'
$diagnostic = Get-LiveProjectIdentity -MovementRoot $movementRoot -VerifiedFiles $result.Files -Schema 2
if ($diagnostic.Schema -ne 2 -or $diagnostic.TickHz -ne 60) {
    throw 'Unexpected diagnostic movement schema or tick rate.'
}
Assert-LiveProjectIdentity $diagnostic $schema2
