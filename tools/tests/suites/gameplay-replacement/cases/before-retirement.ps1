param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReplacementRefused @{id='before-retirement'; expected='do not prove replacement before expiry'; change={param($f) $f.Host[3]=$f.Host[3].Replace('"elapsedNs":750','"elapsedNs":699')}}
'before-retirement'
