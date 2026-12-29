param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$inputSet = New-ObservationFixture
$inputSet.ClientTraces[1].rows = @()
$message = $null
try { $null = Join-LiveObservation @inputSet } catch { $message = $_.Exception.Message }
if (!$message -or !$message.Contains('Missing frozen recipient samples')) {
    throw "Expected Missing frozen recipient samples, observed '$message'"
}
'missing-recipient'
