param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Refuse-Qpc missing-physical-offer 'Unavailable matching original physical A offer.' {$probe.Evidence.OriginalLines.A.Remove('FirstOffer')}
