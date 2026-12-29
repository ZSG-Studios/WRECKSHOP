param($copy)
$installed = New-Toolchain $copy
[IO.File]::WriteAllText("$installed/bin/rustc.exe", 'gnu')
[IO.File]::WriteAllText("$installed/bin/$($targetExamples.CompilerRuntime)", '')
$answer = Get-CargoAnswers $copy 'build'
foreach ($finding in 'changed file *bin/rustc.exe*', "unexpected file *bin/$($targetExamples.CompilerRuntime)*") {
    if ("$answer" -cnotlike "$refused*$finding") { throw "$answer" }
}
