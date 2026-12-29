param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReplacementRefused @{id='dropped-authority-row'; expected='sequence gap'; change={param($f) $f.Host[3]=$f.Host[3].Replace('"sequence":3','"sequence":4')}}
'dropped-authority-row'
