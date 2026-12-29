param([string] $name)

$packages = New-Packages $name
Add-Experience $packages 'second' 'blank'
Assert-PackageRefused $packages 'duplicate package ID blank'
'duplicate-id'
