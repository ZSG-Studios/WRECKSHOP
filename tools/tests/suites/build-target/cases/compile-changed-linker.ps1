param($copy)
$installed = New-Toolchain $copy
$folder = "lib/rustlib/$($pin.Target)/bin"
[IO.File]::WriteAllText("$installed/$folder/rust-lld.exe", 'gnu')
[IO.File]::WriteAllText("$installed/$folder/$($targetExamples.ThreadRuntime)", '')
foreach ($answer in "$(Get-CargoAnswers $copy 'build')", "$(Get-GuestAnswer $copy)") {
    foreach ($finding in "changed file *$folder/rust-lld.exe*", "unexpected file *$folder/$($targetExamples.ThreadRuntime)*") {
        if ($answer -cnotlike "$refused*$finding") { throw $answer }
    }
}
