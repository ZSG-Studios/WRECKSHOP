param([string] $name)

$packages = New-Packages $name
Set-Addons $packages 'experience.toml', 'client/profile.toml', 'server/profile.toml' 'absent-rust'
Assert-PackageRefused $packages 'experience blank: missing addon absent-rust'
'absent-addon'
