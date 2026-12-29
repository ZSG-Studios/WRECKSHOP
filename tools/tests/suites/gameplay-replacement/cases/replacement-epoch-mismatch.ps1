param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReplacementRefused @{id='replacement-epoch-mismatch'; expected='does not match its extraction'; change={param($f) $f.Log[1]=$f.Log[1].Replace('epoch=Some(21)','epoch=Some(19)')}}
'replacement-epoch-mismatch'
