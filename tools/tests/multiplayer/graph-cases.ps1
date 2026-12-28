#Requires -Version 7.2
# Frozen, data-only cases. No Cargo or executable launches.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../live/graph.ps1"

$root = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")
$fixture = @(
    "0wreckshop v0.1.0 ($root/game)|server"
    "1bevy v0.1.0 ($root/engine/bevy)|bevy_log,bevy_state,multi_threaded,std"
    "2bevy_window v0.1.0 ($root/engine/bevy/crates/bevy_window)|"
    '3wgpu-types v1.0.0|'
    "1bevy_rapier2d v0.1.0 ($root/engine/rapier/bindings/bevy_rapier/bevy_rapier2d)|dim2"
    "2bevy_window v0.1.0 ($root/engine/bevy/crates/bevy_window)| (*)"
    "1bevy_rapier3d v0.1.0 ($root/engine/rapier/bindings/bevy_rapier/bevy_rapier3d)|dim3"
    "1lightyear v0.1.0 ($root/engine/lightyear/crates/core/lightyear)|interpolation,netcode,prediction,replication,server,std,udp"
    "2bevy_replicon v0.1.0 ($root/engine/bevy_replicon)|client,server"
)
$clientBase = @($fixture -creplace '\|server$', '|client' -creplace ',server,std,', ',client,std,')
$client = $clientBase + "1bevy_render v0.1.0 ($root/engine/bevy/crates/bevy_render)|"

$derivePath = [IO.Path]::GetFullPath("$root/engine/bevy/crates/bevy_derive")
$deriveRow = "4bevy_derive v0.20.1+wreckshop (proc-macro) ($derivePath)|"
$deriveParents = @($fixture[0..1]) + @(
    "2bevy_internal v0.20.1+wreckshop ($root/engine/bevy/crates/bevy_internal)|"
    "3bevy_app v0.20.1+wreckshop ($root/engine/bevy/crates/bevy_app)|"
)

function Assert-GraphFailure([string] $Message, [scriptblock] $Action) {
    try { & $Action | Out-Null }
    catch {
        if ($_.Exception.Message.Contains($Message)) { return }
        throw
    }
    throw "Expected failure: $Message"
}

$cases = [ordered]@{
    'graphs-and-type-only-origins' = {
        $proof = Assert-LiveRoleGraphs $root $fixture $client
        foreach ($entry in 'wgpu-types v1.0.0 via bevy_window v0.1.0',
            'bevy_window v0.1.0 via bevy_rapier2d v0.1.0') {
            if ($entry -cnotin $proof.TypeOnly) { throw "Missing origin $entry." }
        }
        if (@($proof.ClientControl).Count -ne 1 -or $proof.ClientControl[0] -cne 'Forbidden server package bevy_render.') {
            throw 'Client control did not name the planted package.'
        }
    }
    'proc-macro-rows-and-origins' = {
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
    }
    'proc-macro-malformed-row' = {
        foreach ($row in @(
            "4bevy_derive v0.20.1+wreckshop ($derivePath) (proc-macro)|"
            '4bevy_derive v0.20.1+wreckshop (proc-macro) (proc-macro)|'
            '4bevy_derive v0.20.1+wreckshop (proc-macro) (*)|'
        )) {
            Assert-GraphFailure 'Unreadable Cargo tree row' { ConvertFrom-LiveCargoTree ($deriveParents + $row) }
        }
    }
    'proc-macro-vendored-origin-refused' = {
        foreach ($row in @(
            '4bevy_derive v0.20.1+wreckshop (proc-macro)|'
            "4bevy_derive v0.20.1+wreckshop (proc-macro) ($root/not-vendored/bevy_derive)|"
        )) {
            $wrong = $deriveParents + $row + @($fixture[2..($fixture.Count - 1)])
            Assert-GraphFailure 'bevy_derive must resolve from vendored Bevy.' { Assert-LiveRoleGraphs $root $wrong $client }
        }
    }
    'empty-graph' = { Assert-GraphFailure 'empty role graph' { ConvertFrom-LiveCargoTree @() } }
    'truncated-depth' = { Assert-GraphFailure 'Unexpected Cargo tree depth' { ConvertFrom-LiveCargoTree @($fixture[0], $fixture[2]) } }
    'forbidden-closure' = {
        foreach ($name in 'bevy_render', 'bevy_winit', 'winit', 'wgpu', 'bevy_audio', 'cpal', 'gpui', 'gpui_platform') {
            Assert-GraphFailure "Forbidden server package $name." {
                Assert-LiveRoleGraphs $root ($fixture + "3$name v0.1.0|") $client
            }
        }
    }
    'client-control-missing' = {
        Assert-GraphFailure 'Client negative did not name bevy_render' { Assert-LiveRoleGraphs $root $fixture $clientBase }
    }
    'registry-bevy-refused' = {
        $wrong = @($fixture)
        $wrong[1] = '1bevy v0.1.0|bevy_log,bevy_state,multi_threaded,std'
        Assert-GraphFailure 'bevy must resolve from engine/bevy' { Assert-LiveRoleGraphs $root $wrong $client }
    }
    'opposite-role-refused' = {
        $wrong = @($fixture -creplace '\|server$', '|client,server')
        Assert-GraphFailure 'wreckshop enables the opposite role client' { Assert-LiveRoleGraphs $root $wrong $client }
    }
    'missing-protocol-feature' = {
        $wrong = @($fixture -creplace ',prediction,', ',')
        Assert-GraphFailure 'lightyear lacks required feature prediction' { Assert-LiveRoleGraphs $root $wrong $client }
    }
    'protocol-match' = { Assert-LiveProtocolDigest ('a' * 64) ('A' * 64) }
    'protocol-mismatch' = {
        Assert-GraphFailure 'protocol digests differ' { Assert-LiveProtocolDigest ('a' * 64) ('b' * 64) }
    }
    'protocol-missing' = {
        Assert-GraphFailure 'Missing or invalid protocol SHA-256' { Assert-LiveProtocolDigest ('a' * 64) '' }
    }
}

foreach ($case in $cases.GetEnumerator()) {
    & $case.Value
    Write-Output "PASS $($case.Key)"
}
