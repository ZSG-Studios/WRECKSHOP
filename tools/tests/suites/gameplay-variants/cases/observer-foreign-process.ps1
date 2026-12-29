param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../observer.ps1"
Assert-RejoinObserverRefusal @{Index=1;Key='Process';Value=32;Error='Wrong original observer instance'}
'observer-foreign-process'
