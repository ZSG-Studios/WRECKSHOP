param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../stage.ps1"

$rows = @(Get-LivePinSourceRows $fixture $status)
$pinFile = Join-Path $fixture 'review.pins.psd1'
Write-Fixture $pinFile (Format-LivePinData ([ordered]@{
    Commit = $revision; SourceInputs = @($rows); ArtifactSha256 = $result.ArtifactSha256
    Text = "doesn't execute"; Empty = @()
}))
$loaded = Import-PowerShellDataFile -LiteralPath $pinFile
if ($loaded.SourceInputs.Count -ne 2 -or $loaded.ArtifactSha256.client -cne $result.ArtifactSha256.client -or
    $loaded.Empty.Count -ne 0 -or $loaded.Text -cne "doesn't execute") {
    throw 'Pin data did not import in the consumer format.'
}
