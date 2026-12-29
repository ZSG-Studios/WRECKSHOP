param($copy, $list)
$unrun = 'not run: artifacts-current', 'not run: exports-built', 'not run: startup-catalog',
    'not run: startup-worker', 'not run: adapter-bytes', 'not run: validator-refuses', 'not run: no-build-paths'
$rewrites = 'tools/addons/dotnet/pack.mjs', 'tools/addons/dotnet/validate.mjs',
    'tools/addons/dotnet/build.ps1 Build-ManagedPayload'
# Exercise open rows even after the real register has closed.
foreach ($check in $list.Heavy) {
    $check.State = 'not run'
    $check.Remove('Result')
}
foreach ($row in $list.Adapters | Where-Object Decision -ceq 'rewrite') {
    $row.State = 'replaced'
    $row.Remove('Result')
}
# A replaced adapter stays open until its closing check has a result.
Assert-Findings (Get-OpenWork $list) @($rewrites.ForEach({ "rewrite replaced: $_" }) + $unrun)
(Get-Row $list.Adapters 'tools/addons/dotnet/validate.mjs').State = 'pending'
Assert-Findings (Get-OpenWork $list) @(@("rewrite replaced: $($rewrites[0])", "rewrite pending: $($rewrites[1])",
        "rewrite replaced: $($rewrites[2])") + $unrun)
