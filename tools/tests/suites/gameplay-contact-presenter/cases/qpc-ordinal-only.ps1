param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Refuse-Qpc ordinal-only 'Expected one independent Windows QPC order witness.' {$probe.Evidence.Remove('QpcOrder');$probe.Evidence.CausalOrder=@{}}
