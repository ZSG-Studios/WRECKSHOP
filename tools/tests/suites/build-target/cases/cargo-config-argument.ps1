param($copy)
[void](New-Toolchain $copy)
$commands = foreach ($command in 'build', 'run --locked', 'metadata', 'tree') {
    "$command --config build.rustc-wrapper=x"; "$command --config=build.rustc-wrapper=x" }
Assert-Findings (Get-CargoAnswers $copy $commands) (@('Drop --config. It can replace the compiler or the linker.') * 8)
