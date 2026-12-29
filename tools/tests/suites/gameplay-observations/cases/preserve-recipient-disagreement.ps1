param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

# A validly shaped disagreement must be preserved for the independent comparator.
$inputSet = New-ObservationFixture
$inputSet.ClientTraces[1].rows[0].positionMm[0] = -7
$capture = Join-LiveObservation @inputSet
if ($capture.recipients[3].positionMm[0] -ne -7 -or $capture.authority[0].positionMm[0] -ne 10) {
    throw 'Positive fixture failed: preserve-recipient-disagreement'
}
'preserve-recipient-disagreement'
