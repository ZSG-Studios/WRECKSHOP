param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../observer.ps1"
Assert-RejoinObserverRefusal @{Crash=$true;Index=1;Key='At';Value=97L;Error='Invalid rejoin observer order'}
'observer-reversed-crash-start'
