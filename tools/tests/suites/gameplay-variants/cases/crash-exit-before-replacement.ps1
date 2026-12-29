param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../observer.ps1"
Assert-RejoinObserverRows @($exit,$start,$last) $old $new $frame $true
'crash-exit-before-replacement'
