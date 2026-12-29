param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

$proof = Assert-LiveRoleGraphs $root $fixture $client
foreach ($entry in 'wgpu-types v1.0.0 via bevy_window v0.1.0',
    'bevy_window v0.1.0 via bevy_rapier2d v0.1.0') {
    if ($entry -cnotin $proof.TypeOnly) { throw "Missing origin $entry." }
}
if (@($proof.ClientControl).Count -ne 1 -or $proof.ClientControl[0] -cne 'Forbidden server package bevy_render.') {
    throw 'Client control did not name the planted package.'
}
