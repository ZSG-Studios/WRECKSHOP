param([string] $name)

$packages = New-Packages $name
Add-Experience $packages 'reserved' 'none'
Assert-PackageRefused $packages 'experiences/reserved: ID none is reserved'
'reserved-id'
