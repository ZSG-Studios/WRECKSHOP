param([string] $name)

$packages = New-Packages $name
Set-Addons $packages 'experience.toml' 'movement-rust'
Assert-PackageRefused $packages 'experience blank: addon movement-rust is in neither realm'
'unused-addon'
