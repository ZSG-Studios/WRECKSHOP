param($copy)
[void](New-Toolchain $copy)
$commands = 'build', 'metadata', 'tree' | ForEach-Object { "$_ --% --config build.rustc-wrapper=x" }
# --% takes the rest of its line, so each command gets its own.
$answers = foreach ($command in $commands) {
    pwsh -NoProfile -Command "try {`n& '$copy/tree/tools/cargo.ps1' $command`n} catch { [Console]::WriteLine(`$_.Exception.Message) }"
}
Assert-Findings $answers (@('Drop --%. PowerShell would pass on the rest of the line unread.') * 3)
