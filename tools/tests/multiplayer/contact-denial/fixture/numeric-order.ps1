# Review-only proof input. The caller independently authenticates one causal source
# with the two original baseline observations and the first actual A offer.
function Assert-Rq78ContactDenialOrder(
    [Collections.IDictionary] $Anchor, [object[]] $Baselines, [object[]] $Scripts,
    [Collections.IDictionary] $Order
) {
    $plan = Assert-LiveContactDenialInputs $Anchor $Baselines $Scripts
    $a = $Baselines | Where-Object Participant -CEQ 'A:1'
    $b = $Baselines | Where-Object Participant -CEQ 'B:1'
    if ($Order.RunId -cne $plan.RunId -or
        $Order.SourceRef -isnot [string] -or !$Order.SourceRef -or
        $Order.ABaselineRef -cne $a.SourceRef -or $Order.BBaselineRef -cne $b.SourceRef -or
        $Order.OfferRef -isnot [string] -or !$Order.OfferRef -or
        $Order.OfferRef -cin @($a.SourceRef,$b.SourceRef) -or
        $Order.OfferParticipant -cne 'A:1' -or
        $Order.OfferProcess -isnot [long] -or $Order.OfferProcess -ne $a.Process -or
        $Order.OfferTick -isnot [long] -or $Order.OfferTick -ne $plan.FirstOfferTick -or
        $Order.OfferTarget -isnot [long] -or $Order.OfferTarget -ne ($plan.FirstOfferTick+$plan.InputLeadTicks) -or
        $Order.OfferAction -cne 'take' -or $Order.ScriptSha256 -cne $plan.ClientA.Sha256) {
        throw 'Missing bound first-offer causal evidence.'
    }
    if ($Order.ABaselineOrdinal -isnot [long] -or $Order.ABaselineOrdinal -lt 1 -or
        $Order.BBaselineOrdinal -isnot [long] -or $Order.BBaselineOrdinal -lt 1 -or
        $Order.OfferOrdinal -isnot [long] -or
        $Order.ABaselineOrdinal -eq $Order.BBaselineOrdinal -or
        $Order.ABaselineOrdinal -ge $Order.OfferOrdinal -or
        $Order.BBaselineOrdinal -ge $Order.OfferOrdinal) {
        throw 'Both original baselines must be recorded before the first offer.'
    }
    $plan
}

# Synthetic numeric comparison for the registered fixture only.
function Compare-ContactDenialNumericFixture {
    param(
        [Collections.IDictionary] $Anchor, [object[]] $Baselines, [object[]] $Scripts,
        [Collections.IDictionary] $Binding, [Collections.IDictionary] $Journal,
        [Collections.IDictionary] $Clients, [Collections.IDictionary] $Evidence
    )
    if (!$Evidence) { throw 'Missing independent contact encounter evidence.' }
    $order = $Evidence.CausalOrder
    if ($order -isnot [Collections.IDictionary]) { throw 'Missing independent first-offer causal evidence.' }
    foreach ($name in 'RunId','ABaselineRef','BBaselineRef','SourceRef','OfferRef','OfferParticipant','OfferAction','ScriptSha256') {
        if ($order[$name] -isnot [string] -or !$order[$name]) { throw 'Malformed independent first-offer causal evidence.' }
    }
    if ($order.SourceRef -cne $Evidence.BaselineOrderRef) { throw 'First-offer causal source differs.' }
    $plan = Assert-Rq78ContactDenialOrder $Anchor $Baselines $Scripts $order
    Measure-LiveContactDenialEvidence @PSBoundParameters -Plan $plan
}
