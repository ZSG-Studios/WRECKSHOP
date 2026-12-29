param([string] $name)

$packages = New-Packages $name
$link = "$packages/experiences/blank"
$target = "$Work/$name-target"
Move-Item -LiteralPath $link -Destination $target
[void](New-Item -ItemType Junction -Path $link -Target $target)
try { Assert-PackageRefused $packages 'experiences/blank is a link' }
# Not recursive, so this can only remove the junction itself.
finally { [IO.Directory]::Delete($link) }
if (!(Test-Path -LiteralPath "$target/experience.toml")) { throw 'The junction target was changed.' }
'linked-package'
