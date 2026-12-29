param([string] $name)

# Launch movement where blank was requested, as a substituting loader would.
$packages = New-Packages $name
$movement = "$packages/experiences/movement"
foreach ($file in 'experience.toml', 'shared/profile.toml') {
    Edit-Package "$movement/$file" 'game_mode = "movement"' 'game_mode = "none"'
}
foreach ($file in 'experience.toml', 'client/profile.toml', 'server/profile.toml') {
    Edit-Package "$movement/$file" 'addons = ["movement-rust"]' 'addons = []'
}
$result = Invoke-Wreckshop '--startup', $packages, 'movement'
Assert-None (Test-Startup $result 'movement' (@('loaded movement') + $expectedStartup[1..($expectedStartup.Count - 1)]))
$problems = @(Test-Startup $result 'blank' $expectedStartup)
if ($problems[0] -cne 'loaded movement, requested blank') { throw "Not caught: $($problems -join "`n")" }
'fallback-movement'
