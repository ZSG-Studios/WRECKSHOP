param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$inputSet = New-ObservationFixture
$inputSet.Manifest.processes.BClean = 'client-b'
$message = $null
try { $null = Join-LiveObservation @inputSet } catch { $message = $_.Exception.Message }
if (!$message -or !$message.Contains('Duplicate manifest process identity')) {
    throw "Expected Duplicate manifest process identity, observed '$message'"
}
'reused-clean-process'
