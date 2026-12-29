param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReplacementRefused @{id='client-process-mismatch'; expected='producer identity mismatch'; change={param($f) $f.ClientHeader=$f.ClientHeader.Replace('"process":103','"process":104')}}
'client-process-mismatch'
