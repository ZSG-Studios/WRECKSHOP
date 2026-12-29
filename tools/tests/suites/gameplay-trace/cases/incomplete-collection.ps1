param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='incomplete-collection';reason='completed launcher collection'; change={param($f) $f.Receipt.result='fail'}}
'incomplete-collection'
