param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

Assert-GraphFailure 'Client negative did not name bevy_render' { Assert-LiveRoleGraphs $root $fixture $clientBase }
