param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../stage.ps1"

if ($result.Files.Count -ne 16 -or $result.Programs.Count -ne 3 -or
    $result.ArtifactSha256.module -cne (Get-FileHash -LiteralPath (Join-Path $fixture $module)).Hash) {
    throw 'Complete stage did not produce exact role and module identities.'
}
