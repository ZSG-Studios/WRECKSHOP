param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReplacementRefused @{id='timeout-is-not-replacement'; expected='do not prove replacement before expiry'; change={param($f) $f.Host[2]=$f.Host[2].Replace('"replacement"','"timeout"')}}
'timeout-is-not-replacement'
