param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Refuse-Presenter boot 'Unavailable independently verified Windows QPC domain.' {$order.Domain.VerifiedSameBoot=$false}
