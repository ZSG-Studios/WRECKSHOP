param([string] $name)

$packages = New-Packages $name
[IO.File]::Delete("$packages/experiences/blank/server/profile.toml")
Assert-PackageRefused $packages 'missing file experiences/blank/server/profile.toml'
'missing-profile'
