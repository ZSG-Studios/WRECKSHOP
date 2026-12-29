param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../observer.ps1"
Assert-RejoinObserverRows @($joined,$live) $old $new $frame $false
'live-original-after-frame'
