param([string] $name)

$packages = New-Packages $name
Set-Mode $packages 'arcade'
Assert-PackageRefused $packages 'experience blank: unknown game mode arcade'
'unknown-mode'
