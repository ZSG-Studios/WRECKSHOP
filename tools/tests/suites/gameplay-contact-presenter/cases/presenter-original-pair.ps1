param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$fixture=New-PresenterFixture
$joined=Compare-ContactPresenterRuns @fixture
if ($joined.EvidenceRole -cne 'JoinedWindowsQpcOriginalStreams' -or $joined.Authority.Count -ne 52 -or
    $joined.CueProjection.GuestVerdict -cne 'Missing-Daybreak' -or
    $joined.CausalEvidence.AOfferAfterTick -ne 1024 -or $joined.CausalEvidence.AOfferConfirmedTick -ne 1024 -or
    $joined.CausalEvidence.FirstOfferBounds.Lower -ne 102 -or $joined.CausalEvidence.BBaselineBounds.Upper -ne 101 -or
    $fixture.Inputs.Evidence.QpcOrder.A.Contains('Process')) { throw 'Unexpected presenter projection.' }
'PASS presenter-original-pair'
