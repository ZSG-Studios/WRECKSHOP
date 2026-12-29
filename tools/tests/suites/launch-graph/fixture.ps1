# Frozen data only. Each case gets its own graph and script scope.
. "$PSScriptRoot/../../../live/graph.ps1"
$root = [IO.Path]::GetFullPath("$PSScriptRoot/../../../..")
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
