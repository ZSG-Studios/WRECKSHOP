param([string] $name)

$packages = New-Packages $name
Edit-Package "$packages/experiences/blank/client/profile.toml" '"client"' '"server"'
Assert-PackageRefused $packages 'experiences/blank/client/profile.toml: realm server'
'wrong-realm'
