param($copy)
# -Offline, so a missing refusal downloads nothing.
Edit-Tooling "$copy/tree" 'tools/cargo.ps1' 'throw' 'throw'
$pwsh = [Environment]::ProcessPath
$output = & $pwsh -NoProfile -Command "`$env:Path = [Environment]::SystemDirectory
    try { & '$copy/tree/tools/windows/setup.ps1' -Offline } catch { `$_.Exception.Message }"
Assert-Findings $output 'Git is not on Path. Install Git for Windows.'
