param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

foreach ($name in 'bevy_render', 'bevy_winit', 'winit', 'wgpu', 'bevy_audio', 'cpal', 'gpui', 'gpui_platform') {
    Assert-GraphFailure "Forbidden server package $name." {
        Assert-LiveRoleGraphs $root ($fixture + "3$name v0.1.0|") $client
    }
}
