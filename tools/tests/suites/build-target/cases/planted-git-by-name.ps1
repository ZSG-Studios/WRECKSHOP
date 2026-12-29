param($copy)
# Wasmtime's build scripts ask for git by name, so Windows looks it up on Path.
[void](New-Toolchain $copy)
$planted = foreach ($folder in "$data/tools/bin", "$rust/bin", $paths.zig, $paths.node) {
    [IO.Path]::GetFullPath("$copy/tree/$([IO.Path]::GetRelativePath($root, $folder))/git.exe")
}
foreach ($file in $planted) { Add-File $file }
$where = "$([Environment]::SystemDirectory)/where.exe"
$found = @(pwsh -NoProfile -Command ". '$copy/tree/tools/workspace.ps1'; Invoke-InWorkspace { & '$where' git }" |
    ForEach-Object { [IO.Path]::GetFullPath($_) })
Assert-Findings $found[0] $gitProgram
# The control: the lookup does see every planted one, only later.
Assert-Findings @($planted | Where-Object { $_ -notin $found }) @()
