param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$inputSet = New-TraceFixture
'client_cue local_us=4 epoch=22 tick=2 id=201' | Add-Content -LiteralPath (Join-Path $inputSet.LogDirectory 'b2.log')
$result = ConvertFrom-LiveTrace @inputSet
if ($result.recipients[5].cueIds.Count -ne 1 -or $result.recipients[5].cueIds[0] -cne '201') {
    throw 'Fixture failed: baseline-replay-remains-visible'
}
'baseline-replay-remains-visible'
