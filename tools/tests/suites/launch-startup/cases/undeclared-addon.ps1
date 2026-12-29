param([string] $name)

$packages = New-Packages $name
Set-Addons $packages 'client/profile.toml' 'movement-rust'
Assert-PackageRefused $packages 'experience blank: client selects undeclared addon movement-rust'
'undeclared-addon'
