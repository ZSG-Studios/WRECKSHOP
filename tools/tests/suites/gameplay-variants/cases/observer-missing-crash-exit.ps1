param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../observer.ps1"
Assert-RejoinObserverRefusal @{Crash=$true;Index=0;Key='HasExited';Value=$false;Error='Original lifetime not observed'}
'observer-missing-crash-exit'
