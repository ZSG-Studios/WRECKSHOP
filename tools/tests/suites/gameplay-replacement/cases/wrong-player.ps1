param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReplacementRefused @{id='wrong-player'; expected='do not prove replacement before expiry'; change={param($f) $f.Host[3]=$f.Host[3].Replace('"player":40','"player":64')}}
'wrong-player'
