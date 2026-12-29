param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$fixture = New-ReplacementFixture
Save-ReplacementFixture $fixture
$result = @(Read-LiveReplacement -Sources $fixture.Sources -Step $fixture.Step)
if ($result.Count -ne 1 -or $result[0].Presentation.Frame -ne 42 -or $result[0].Presentation.Process -ne 103 -or
    $result[0].Presentation.ReadbackLine -ne 3 -or $result[0].Authority.Player -ne 40 -or
    $result[0].Authority.ActivationTick -ne 81 -or $result[0].Authority.RetiredAtNs -ne 700 -or
    $result[0].Authority.ActivatedAtNs -ne 750 -or $null -ne $result[0].Authority.OldExpiryNs -or
    $result[0].Authority.Claim.Schema -ne 2 -or $result[0].Authority.Claim.AdmissionRef -ne 3 -or
    $result[0].Authority.OriginalEpoch -ne 19 -or $result[0].Authority.ReplacementEpoch -ne 21) {
    throw 'Positive fixture failed: concurrent-matched-observations'
}
'concurrent-matched-observations'
