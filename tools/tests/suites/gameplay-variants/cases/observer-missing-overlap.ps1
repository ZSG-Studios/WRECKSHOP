param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../observer.ps1"
Assert-RejoinObserverRefusal @{Rows=@($joined);Error='Missing rejoin observer rows'}
'observer-missing-overlap'
