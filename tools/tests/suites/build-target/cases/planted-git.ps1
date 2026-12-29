param($copy)
# The check before Cargo reads neither the Zig nor the Node folder.
[void](New-Toolchain $copy)
$marker = [IO.Path]::GetFullPath("$copy/ran.txt")
foreach ($folder in $paths.zig, $paths.node) {
    Add-File "$copy/tree/$([IO.Path]::GetRelativePath($root, $folder))/git.cmd" "@echo planted> `"$marker`""
}
Assert-Findings (Get-CargoAnswers $copy 'build') 'cargo started'
if (Test-Path -LiteralPath $marker) { throw 'cargo.ps1 started the planted git.' }
# Addon builds hash the engine inside the same environment.
$tools = "$copy/tree/tools"
pwsh -NoProfile -Command ". '$tools/discovery.ps1'; . '$tools/workspace.ps1'; Invoke-InWorkspace { Get-TreeIdentity '$root' '.cargo' }" | Out-Null
if ($LASTEXITCODE -or (Test-Path -LiteralPath $marker)) { throw 'The engine hash started the planted git.' }
