param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Refuse-Qpc different-boot 'Unavailable independently verified Windows QPC domain.' {$card.Domain.VerifiedSameBoot=$false}
