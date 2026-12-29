param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$encounter=New-ContactNumericFixture
$outcome=Compare-ContactDenialNumericFixture @encounter
if($outcome.EvidenceRole -cne 'OfflineNumericFixture' -or $outcome.Authority.Count -ne 52 -or $outcome.Comparison.RestoredCueId -cne '51' -or
    $outcome.CueProjection.GuestVerdict -cne 'Missing-Daybreak' -or $outcome.Plan.ClientB.Bytes -or
    ([Text.Encoding]::ASCII.GetString($outcome.Plan.ClientA.Bytes).Split([char]10).Count-1) -ne 12){
    throw 'Combined public projection differs'
}
'PASS composed-original-contact-encounter'
