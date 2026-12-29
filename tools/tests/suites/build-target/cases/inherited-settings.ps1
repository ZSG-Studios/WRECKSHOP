param($copy)
$before = @{}
try {
    foreach ($name in $inherited + $replaced.Keys + $passedOn) {
        $before[$name] = [Environment]::GetEnvironmentVariable($name)
        [Environment]::SetEnvironmentVariable($name, 'absent-tool.exe')
    }
    # A literal table ignores letter case, as Windows does.
    $inside = @{}
    Invoke-InWorkspace {
        foreach ($name in $before.Keys) { $inside[$name] = [Environment]::GetEnvironmentVariable($name) }
    }
    Assert-Findings @($inherited | Where-Object { $null -ne $inside[$_] }) @()
    Assert-Findings @($passedOn | Where-Object { $inside[$_] -cne 'absent-tool.exe' }) @()
    foreach ($name in $replaced.Keys) { Assert-Findings $inside[$name] $replaced[$name] }
    Assert-Findings @($inherited + $replaced.Keys + $passedOn | Where-Object {
            [Environment]::GetEnvironmentVariable($_) -cne 'absent-tool.exe' }) @()
} finally {
    foreach ($name in $before.Keys) { [Environment]::SetEnvironmentVariable($name, ($before[$name] ?? [NullString]::Value)) }
}
