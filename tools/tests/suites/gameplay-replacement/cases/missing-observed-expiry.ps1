param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$fixture = New-ReplacementFixture
$fixture.Host[2] = $fixture.Host[2].Replace('"deadlineBits":"4024000000000000"','"deadlineBits":null').Replace('"oldExpiryNs":null','"oldExpiryNs":950')
Save-ReplacementFixture $fixture
$result = @(Read-LiveReplacement -Sources $fixture.Sources -Step $fixture.Step)
if ($result.Count -ne 1 -or $result[0].Contains('Authority')) { throw 'Absent expiry was substituted' }
'missing-observed-expiry'
