param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$encounter=New-ContactQpcFixture
$got=Compare-LiveContactDenialEncounter @encounter
if($got.EvidenceRole -cne 'JoinedWindowsQpcOriginalStreams' -or $got.Authority.Count -ne 52 -or
    $got.CausalEvidence.BBaselineBounds.Upper -ne 101 -or $got.CausalEvidence.FirstOfferBounds.Lower -ne 102 -or
    $got.Plan.ClientB.Bytes -or $got.CueProjection.GuestVerdict -cne 'Missing-Daybreak'){throw 'QPC synthetic joined projection differs'}
'PASS exact one-counter separation with unchanged authority and cue windows'
