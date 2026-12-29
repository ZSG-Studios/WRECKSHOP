param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$inputSet = New-ObservationFixture
$inputSet.ClientTraces[1].rows[0].Remove('cueIds')
$message = $null
try { $null = Join-LiveObservation @inputSet } catch { $message = $_.Exception.Message }
if (!$message -or !$message.Contains('missing cueIds')) {
    throw "Expected missing cueIds, observed '$message'"
}
'missing-cues'
