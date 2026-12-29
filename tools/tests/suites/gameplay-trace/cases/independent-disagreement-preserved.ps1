param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$inputSet = New-TraceFixture
$path = Join-Path $inputSet.LogDirectory 'b2.log'
(Get-Content -Raw -LiteralPath $path).Replace('[30, 0, 0]','[-7, 0, 0]') | Set-Content -NoNewline -LiteralPath $path
$result = ConvertFrom-LiveTrace @inputSet
if ($result.recipients[5].positionMm[0] -ne -7 -or $result.authority[2].positionMm[0] -ne 30) {
    throw 'Fixture failed: independent-disagreement-preserved'
}
'independent-disagreement-preserved'
