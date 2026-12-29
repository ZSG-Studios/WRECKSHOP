param([string] $name)

$packages = New-Packages $name
Edit-Package "$packages/experiences/blank/experience.toml" 'game_mode = "none"' ''
Assert-PackageRefused $packages 'experiences/blank/experience.toml', 'missing field `game_mode`'
'missing-mode'
