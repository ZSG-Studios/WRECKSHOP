param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$toy=New-ToyContactScenarioInputs
$scenario=New-LiveContactDenialScenario $toy.Selection $toy.Anchor
$closed=Complete-LiveContactDenialScenario $scenario $toy.OriginalA $toy.Closure
if ($toy.Closure.Inputs.Evidence.QpcOrder.Domain.Contains('VerifiedSameBoot') -or $closed.GuestVerdict -cne 'Missing-Daybreak' -or $closed.Physical.Authority.Count -ne 52 -or
    $closed.Physical.EvidenceRole -cne 'JoinedWindowsQpcOriginalStreams' -or
    $closed.Physical.CausalEvidence.AOfferConfirmedTick -ne 1024 -or
    $closed.Physical.CausalEvidence.BBaselineBounds.Upper -ne 101) {
    throw 'Physical contact evidence or independent guest requirement changed.'
}
'PASS contact-scenario-closed-presenter-with-separate-guest-hold'
