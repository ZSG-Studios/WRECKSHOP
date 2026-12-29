param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='wrong-client-attempt';reason='mismatched observed scenario checkpoint'; change={param($f) $f.Launcher.phases[2].process=103}}
'wrong-client-attempt'
