param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../stage.ps1"

$tick59 = '9E8F37B5A3FB0E3F2D06FFC3A841297C87312645761AB7A276A7E137B085C77B'
Assert-PinFailure 'differs from the reviewed protocol SHA-256' {
    Assert-LiveProjectIdentity $result.ProjectIdentity $tick59
}
