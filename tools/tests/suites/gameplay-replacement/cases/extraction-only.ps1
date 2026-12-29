param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$fixture = New-ReplacementFixture
$fixture.Log = $fixture.Log[0..1]
Save-ReplacementFixture $fixture
if (@(Read-LiveReplacement -Sources $fixture.Sources -Step $fixture.Step).Count) { throw 'Extraction alone emitted presentation' }
'extraction-only'
