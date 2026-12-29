param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ReplacementRefused @{id='unrelated-readback-frame'; expected='does not match its extraction'; change={param($f) $f.Log[2]=$f.Log[2].Replace('bevy_frame=42','bevy_frame=43')}}
'unrelated-readback-frame'
