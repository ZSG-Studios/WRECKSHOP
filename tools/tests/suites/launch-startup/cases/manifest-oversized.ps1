param([string] $name)

$packages = New-Packages $name
Set-FileSize "$packages/experiences/blank/experience.toml" ($sizeLimit + 1)
Assert-PackageRefused $packages 'experiences/blank/experience.toml', 'exceeds size limit'
'manifest-oversized'
