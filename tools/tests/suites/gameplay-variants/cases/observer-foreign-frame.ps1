param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../observer.ps1"
Assert-RejoinObserverRefusal @{Index=0;Key='Frame';Value=43;Error='Rejoin frame binding differs'}
'observer-foreign-frame'
