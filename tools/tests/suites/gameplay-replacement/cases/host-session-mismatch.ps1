param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReplacementRefused @{id='host-session-mismatch'; expected='producer identity mismatch'; change={param($f) $f.Host[0]=$f.Host[0].Replace('"sessionId":77','"sessionId":78')}}
'host-session-mismatch'
