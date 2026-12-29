#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../common.ps1"

# Compare the actual dispatch targets as well as the public command lists.
$liveTargets = @{
    'live-stage' = 'live/stage.ps1'
    'live-normalize' = 'wreckshop.ps1'
    'live-rejoin-review' = 'wreckshop.ps1'
    'live-gameplay-review' = 'live/gameplay/review.ps1'
    'live-compare' = 'tests/multiplayer/compare.ps1'
    'live-performance' = 'live/performance.ps1'
    'live-frames' = 'tests/multiplayer/frames.ps1'
    'test-live-graph' = 'tests/multiplayer/graph-cases.ps1'
    'test-live-compare' = 'tests/multiplayer/compare-cases.ps1'
    'test-live-observations' = 'tests/multiplayer/observations.ps1'
    'test-live-performance' = 'tests/multiplayer/performance-cases.ps1'
    'test-live-impairment' = 'tests/multiplayer/impairment-cases.ps1'
    'test-live-simulator' = 'tests/multiplayer/simulator-cases.ps1'
    'test-live-contact-denial' = 'tests/multiplayer/contact-denial-cases.ps1'
    'test-live-pins' = 'tests/multiplayer/pins-cases.ps1'
    'test-live-trial-routing' = 'tests/multiplayer/trial-routing-cases.ps1'
    'test-live-trial-closure' = 'tests/multiplayer/trial-closure-cases.ps1'
    'test-live-trial-rust' = 'tests/multiplayer/trial-rust-cases.ps1'
    'test-live-rejoin' = 'tests/multiplayer/rejoin-cases.ps1'
    'test-live-replacement' = 'tests/multiplayer/replacement-cases.ps1'
    'test-live-variants' = 'tests/multiplayer/variants-cases.ps1'
    'test-live-trace' = 'tests/multiplayer/trace-cases.ps1'
    'test-live-fixtures' = 'tests/multiplayer/runner-cases.ps1'
}
$xmakeSource = Get-Content -LiteralPath "$root/xmake.lua" -Raw
$routes = @([regex]::Matches($xmakeSource, '(?m)^\s*\["((?:test-)?live-[^"]+)"\]\s*=\s*\{path\.join\(tools,\s*([^)]+)\)'))
$actualTargets = @($routes | ForEach-Object {
    $path = ($_.Groups[2].Value -split ',\s*' | ForEach-Object { $_.Trim('"') }) -join '/'
    "$($_.Groups[1].Value)=$path"
})
$expectedTargets = @($liveTargets.Keys | ForEach-Object { "$_=$($liveTargets[$_])" })
$problems = @(Compare-Cases $expectedTargets $actualTargets)
if ($problems) { throw "Xmake live script targets differ:`n$($problems -join "`n")" }
