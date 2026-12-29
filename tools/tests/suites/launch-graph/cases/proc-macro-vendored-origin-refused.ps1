param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

foreach ($row in @(
    '4bevy_derive v0.20.1+wreckshop (proc-macro)|'
    "4bevy_derive v0.20.1+wreckshop (proc-macro) ($root/not-vendored/bevy_derive)|"
)) {
    $wrong = $deriveParents + $row + @($fixture[2..($fixture.Count - 1)])
    Assert-GraphFailure 'bevy_derive must resolve from vendored Bevy.' { Assert-LiveRoleGraphs $root $wrong $client }
}
