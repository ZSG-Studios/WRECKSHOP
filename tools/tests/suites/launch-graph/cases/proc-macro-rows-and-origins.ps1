param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

$server = $deriveParents + $deriveRow + @(
    '1serde v1.0.230|derive'
    '2serde_derive v1.0.230 (proc-macro)|'
) + @($fixture[2..($fixture.Count - 1)])
$proof = Assert-LiveRoleGraphs $root $server $client
$derive = $proof.Server | Where-Object Name -CEQ 'bevy_derive'
$registry = $proof.Server | Where-Object Name -CEQ 'serde_derive'
if ($derive.Path -cne $derivePath -or $derive.Version -cne '0.20.1+wreckshop' -or
    $derive.Parent.Name -cne 'bevy_app' -or $registry.Path -or
    $registry.Version -cne '1.0.230' -or $registry.Parent.Name -cne 'serde' -or
    $derive.Features.Count -or $registry.Features.Count) {
    throw 'Procedural macro row did not preserve package, origin, features and ancestry.'
}
