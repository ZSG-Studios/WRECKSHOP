param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Refuse-Qpc missing-offer-eligibility 'Unavailable original A first offer and passive B.' {$card.A.FirstOffer.Remove('AfterTick')}
