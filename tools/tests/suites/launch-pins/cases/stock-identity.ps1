param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../stage.ps1"

if ($result.ProjectIdentity.Schema -ne 1 -or $result.ProjectIdentity.TickHz -ne 60) {
    throw 'Unexpected movement identity schema or tick rate.'
}
Assert-LiveProjectIdentity $result.ProjectIdentity $baseline
