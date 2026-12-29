param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Refuse-Qpc offer-on-cue-line 'Unavailable matching original physical A offer.' {
    $card.A.FirstOffer.Line=511L
    $probe.Evidence.OriginalLines.A.FirstOffer.Line=511L
}
