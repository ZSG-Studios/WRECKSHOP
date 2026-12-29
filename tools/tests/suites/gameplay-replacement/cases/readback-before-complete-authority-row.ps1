param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$fixture = New-ReplacementFixture
$fixture.Step.Kind = 'ReplacementInsideTimeout'
$tail = $fixture.Host[3].Substring('{"kind":"admittedPeer","sequence":3,'.Length)
$fixture.Host = $fixture.Host[0..2]
Save-ReplacementFixture $fixture
$path = Join-Path $fixture.Sources.LogDirectory $fixture.Sources.HostAuthority
Add-Content -LiteralPath $path -NoNewline -Value '{"kind":"admittedPeer","sequence":3,' -Encoding utf8
$result = @(Read-LiveReplacement -Sources $fixture.Sources -Step $fixture.Step)
if ($result.Count -ne 1 -or !$result[0].Presentation -or $result[0].Contains('Authority')) {
    throw 'Positive fixture failed: readback-before-complete-authority-row'
}
'readback-before-complete-authority-row'
