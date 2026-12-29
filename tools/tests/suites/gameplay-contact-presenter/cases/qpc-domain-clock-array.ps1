param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Refuse-Qpc domain-clock-array 'Unavailable independently verified Windows QPC domain.' {$card.Domain.Clock=@($card.Domain.Clock)}
