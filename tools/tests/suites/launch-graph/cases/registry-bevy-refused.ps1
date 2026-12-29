param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

$wrong = @($fixture)
$wrong[1] = '1bevy v0.1.0|bevy_log,bevy_state,multi_threaded,std'
Assert-GraphFailure 'bevy must resolve from engine/bevy' { Assert-LiveRoleGraphs $root $wrong $client }
