param($copy)
[void](New-Toolchain $copy)
[IO.File]::WriteAllText("$copy/tree/.data/tools/bin/zig-cc.exe", 'gnu')
$answer = Get-CargoAnswers $copy 'build'
if ("$answer" -cnotlike "${refused}changed file *zig-cc.exe") { throw "$answer" }
