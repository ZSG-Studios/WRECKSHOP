param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../observer.ps1"
Assert-RejoinObserverRefusal @{Index=1;Key='At';Value=100L;Error='Invalid rejoin observer order'}
'observer-equal-observation-times'
