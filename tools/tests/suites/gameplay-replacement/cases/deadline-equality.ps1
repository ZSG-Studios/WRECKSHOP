param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReplacementRefused @{id='deadline-equality'; expected='do not prove replacement before expiry'; change={param($f) $f.Host[3]=$f.Host[3].Replace('4023FFFFFFFFFFFF','4024000000000000')}}
'deadline-equality'
