param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Refuse-Qpc alias-origins 'Expected distinct retained original A and B streams.' {$card.B.StreamRef=$card.A.StreamRef;$probe.Evidence.OriginalLines.B.SourceRef=$card.A.StreamRef}
