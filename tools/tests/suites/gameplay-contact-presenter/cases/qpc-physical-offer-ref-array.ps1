param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Refuse-Qpc physical-offer-ref-array 'Unavailable matching original physical A offer.' {$probe.Evidence.OriginalLines.A.FirstOffer.RecordRef=@($probe.Evidence.OriginalLines.A.FirstOffer.RecordRef)}
