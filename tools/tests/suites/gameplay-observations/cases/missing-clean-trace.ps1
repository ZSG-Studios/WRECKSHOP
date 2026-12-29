param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$inputSet = New-ObservationFixture
$inputSet.ClientTraces = @($inputSet.ClientTraces[0],$inputSet.ClientTraces[1],$inputSet.ClientTraces[3])
$message = $null
try { $null = Join-LiveObservation @inputSet } catch { $message = $_.Exception.Message }
if (!$message -or !$message.Contains('Missing frozen recipient samples')) {
    throw "Expected Missing frozen recipient samples, observed '$message'"
}
'missing-clean-trace'
