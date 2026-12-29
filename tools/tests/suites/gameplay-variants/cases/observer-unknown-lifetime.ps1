param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../observer.ps1"
Assert-RejoinObserverRefusal @{Index=1;Key='HasExited';Value=$null;Error='Original lifetime not observed'}
'observer-unknown-lifetime'
