param($copy)
$installed = New-Toolchain $copy
[IO.Directory]::Move($installed, "$copy/elsewhere")
[void](New-Item -ItemType Junction -Path $installed -Target "$copy/elsewhere")
$answer = Get-CargoAnswers $copy 'build'
if ("$answer" -cnotlike "${refused}refused link *") { throw "$answer" }
