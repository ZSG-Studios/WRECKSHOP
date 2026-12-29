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
Add-Content -LiteralPath $path -Value $tail -Encoding utf8
$result = @(Read-LiveReplacement -Sources $fixture.Sources -Step $fixture.Step)
if ($result.Count -ne 1 -or $result[0].Authority.ActivationSequence -ne 3 -or
    $result[0].Authority.ActivationTick -ne 81 -or $result[0].Presentation.EvidenceId -cne 'replacement-frame-42-line-3') {
    throw 'Positive fixture failed: immediate-replacement-after-append'
}
'immediate-replacement-after-append'
