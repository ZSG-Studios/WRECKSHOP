param([string] $name)

$packages = New-Packages $name
Set-Mode $packages ''
Assert-PackageRefused $packages 'experience blank: empty game mode'
'empty-mode'
