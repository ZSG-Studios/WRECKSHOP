param($copy)
[void](New-Toolchain $copy)
Assert-Findings (Get-CargoAnswers $copy ($compiling + 'metadata', 'tree')) (@('cargo started') * 7)
