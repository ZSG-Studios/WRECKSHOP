param([string] $name)

$packages = New-Packages $name
Edit-Package "$packages/experiences/blank/shared/profile.toml" '"none"' '"movement"'
Assert-PackageRefused $packages 'experience blank: game mode none differs from shared profile movement'
'mode-mismatch'
