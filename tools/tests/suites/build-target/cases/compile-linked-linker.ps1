param($copy)
# The files are the recorded ones, but a folder on the way to them is a link.
$installed = New-Toolchain $copy
[IO.Directory]::Move("$installed/lib/rustlib", "$copy/elsewhere")
[void](New-Item -ItemType Junction -Path "$installed/lib/rustlib" -Target "$copy/elsewhere")
$answer = "$(Get-CargoAnswers $copy 'build')"
if ($answer -cnotlike "${refused}*refused link *lib/rustlib*") { throw $answer }
