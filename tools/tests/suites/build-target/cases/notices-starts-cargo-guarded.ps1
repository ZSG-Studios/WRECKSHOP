param($copy)
$settings = 'RUSTFLAGS', 'CARGO_ENCODED_RUSTFLAGS', 'RUSTC_WRAPPER', 'CARGO_BUILD_TARGET', 'CARGO_REGISTRY_TOKEN', 'GITHUB_TOKEN'
$seen = "@('$($settings -join "', '")') | Where-Object { [Environment]::GetEnvironmentVariable(`$_) }"
Edit-CargoStart $copy "cargo started|`$env:CARGO_HOME|`$($seen)"
# The first start answers. The second must pass the same pins, whatever the script named its variables between them.
$answer = '{"packages":[],"workspace_members":[],"resolve":{"nodes":[]}}'
Edit-File "$copy/tree/tools/workspace.ps1" 'throw "cargo started' "if (`$Arguments -ccontains 'metadata') { `$global:LASTEXITCODE = 0; return '$answer' }; throw `"cargo started"
$installed = Add-Toolchain $copy
# An empty lockfile names no crate, so the cache check passes without any.
Add-File "$copy/tree/Cargo.lock"
$run = {
    $before = @{}
    try {
        foreach ($name in $settings) {
            $before[$name] = [Environment]::GetEnvironmentVariable($name)
            [Environment]::SetEnvironmentVariable($name, 'absent-tool.exe')
        }
        pwsh -NoProfile -Command "try {& '$copy/tree/tools/notices.ps1' -Check -CargoHome '$copy/home' } catch { [Console]::WriteLine(`$_.Exception.Message) }"
    } finally {
        foreach ($name in $before.Keys) { [Environment]::SetEnvironmentVariable($name, ($before[$name] ?? [NullString]::Value)) }
    }
}
Assert-Findings "$(& $run)" "cargo started|$copy/home|"
Add-File "$copy/.cargo/config.toml" '[env]'
$output = "$(& $run)"
$planted = [IO.Path]::GetFullPath("$copy/.cargo/config.toml")
if ($output -cne "Cargo would read settings from outside this checkout: $planted") { throw $output }
Remove-Item -LiteralPath "$installed/.record"
$output = "$(& $run)"
if ($output -cnotlike "${refused}no file record in *") { throw $output }
