param([string] $name)

$packages = New-Packages $name
Set-FileSize "$packages/experiences/blank/experience.toml" $sizeLimit
Assert-Blank $packages
'manifest-at-limit'
