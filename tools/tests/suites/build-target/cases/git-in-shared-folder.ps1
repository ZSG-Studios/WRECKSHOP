param($copy)
Edit-Tooling "$copy/tree" 'tools/cargo.ps1' 'throw' 'throw'
Add-File "$copy/shims/git.cmd"
$folder = [IO.Path]::GetFullPath("$copy/shims")
$pinned = 'cargo.exe', 'rustc.exe', 'zig.exe', 'node.exe', 'xmake.exe', 'clang.exe', 'dotnet.exe', 'zig.cmd'
$script = "`$env:Path = '$folder;' + `$env:Path; . '$copy/tree/tools/workspace.ps1'
    foreach (`$name in '', '$($pinned -join "', '")') {
        if (`$name) { [IO.File]::WriteAllText('$folder/' + `$name, '') }
        try { Invoke-InWorkspace { 'ran' } } catch { `$_.Exception.Message }
        if (`$name) { [IO.File]::Delete('$folder/' + `$name) }
    }"
Assert-Findings @(pwsh -NoProfile -Command $script) (@('ran') + @($pinned | ForEach-Object {
    "$folder holds $_ beside git, which would run before the pinned tools. Put a folder with only Git first on Path." }))
