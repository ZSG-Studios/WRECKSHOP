param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../observer.ps1"
Assert-RejoinObserverRefusal @{Rows=@($live,$joined);Error='Invalid rejoin observer order'}
'observer-reversed-events'
