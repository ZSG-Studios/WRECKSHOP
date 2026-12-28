#Requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('role-graph', 'build-server', 'build-worker', 'test-server', 'test-worker', 'test-world',
        'check-rust-worker', 'startup-blank')]
    [string] $Command,
    [Parameter(Mandatory)] [string] $Linker,
    [Parameter(Mandatory)] [ValidatePattern('\A[0-9A-Fa-f]{64}\z')] [string] $LinkerSha256
)

$ErrorActionPreference = 'Stop'
if (!$IsLinux -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'Linux x64 is required.'
}
$root = [IO.Path]::GetFullPath("$PSScriptRoot/../..")
$data = "$root/.data/linux"
$tools = "$data/tools"
$target = 'x86_64-unknown-linux-gnu'
$cargoHome = "$data/cargo"
$targetDir = if ($Command -eq 'test-world') { "$data/target/world" } else { "$data/target/headless" }
if (![IO.Path]::IsPathFullyQualified($Linker) -or
    (Get-FileHash -LiteralPath $Linker).Hash -ine $LinkerSha256) {
    throw 'The qualified absolute native compiler driver and matching SHA-256 are required.'
}

# Cargo reads configuration in the working directory, every ancestor, and its home.
# The tracked workspace configuration is the only accepted source.
for ($path = [IO.Path]::GetDirectoryName($root); $path; $path = [IO.Path]::GetDirectoryName($path)) {
    foreach ($name in 'config', 'config.toml') {
        if (Test-Path -LiteralPath "$path/.cargo/$name") { throw "Unexpected ancestor Cargo configuration: $path/.cargo/$name" }
    }
}
foreach ($name in 'config', 'config.toml') {
    if (Test-Path -LiteralPath "$cargoHome/$name") { throw "Unexpected Cargo home configuration: $name" }
}
if (Test-Path -LiteralPath "$root/.cargo/config") { throw 'Unexpected legacy workspace Cargo configuration.' }

& "$PSScriptRoot/setup.ps1" doctor | Out-Host

function New-HeadlessProcess([string] $Executable, [string[]] $Arguments) {
    $start = [Diagnostics.ProcessStartInfo]::new($Executable)
    $start.UseShellExecute = $false
    $start.WorkingDirectory = $root
    foreach ($key in @($start.Environment.Keys)) {
        if ($key -cmatch '^(?:CARGO.*|RUST.*|CC(?:_.*)?|CXX(?:_.*)?|AR(?:_.*)?|CFLAGS(?:_.*)?|CXXFLAGS(?:_.*)?|LD(?:_.*)?|PKG_CONFIG.*|DISPLAY|WAYLAND_DISPLAY)$' -and $key -cne 'CARGO_BUILD_JOBS') {
            [void]$start.Environment.Remove($key)
        }
    }
    $start.Environment['PATH'] = "$tools/rust/bin:/usr/bin:/bin"
    $start.Environment['CARGO_HOME'] = $cargoHome
    $start.Environment['CARGO_TARGET_DIR'] = $targetDir
    $start.Environment['CARGO_NET_OFFLINE'] = 'true'
    $start.Environment['RUSTC'] = "$tools/rust/bin/rustc"
    $start.Environment['RUSTDOC'] = "$tools/rust/bin/rustdoc"
    $start.Environment['CARGO_TARGET_X86_64_UNKNOWN_LINUX_GNU_LINKER'] = $Linker
    $start.Environment['CC'] = $Linker
    $start.Environment['TMPDIR'] = "$data/tmp"
    $start.Environment['TMP'] = "$data/tmp"
    $start.Environment['TEMP'] = "$data/tmp"
    foreach ($arg in $Arguments) { $start.ArgumentList.Add($arg) }
    return $start
}

function Invoke-LinuxCpuProcess([Diagnostics.ProcessStartInfo] $Start, [string] $Step, [int] $TimeoutMs = -1) {
    $process = [Diagnostics.Process]::Start($Start)
    try {
        if ($Start.RedirectStandardOutput) { $output = $process.StandardOutput.ReadToEndAsync() }
        if (!$process.WaitForExit($TimeoutMs)) {
            $process.Kill($true)
            $process.WaitForExit()
            throw "$Step timed out."
        }
        if ($Start.RedirectStandardOutput) {
            $output.GetAwaiter().GetResult().TrimEnd([char]10) -csplit '\r?\n'
        }
        if ($process.ExitCode) { throw "$Step failed (exit $($process.ExitCode))." }
    } finally {
        $process.Dispose()
    }
}

[void][IO.Directory]::CreateDirectory("$data/tmp")
$cargo = "$tools/rust/bin/cargo"
$roleFlags = @('--no-default-features', '--features', 'server')
$roleDirectory = "$targetDir/$target/debug"
if ($Command -eq 'role-graph') {
    . "$PSScriptRoot/../live/graph.ps1"
    $arguments = @('tree', '--locked', '--offline', '-p', 'wreckshop', '--target', $target,
        '--edges', 'normal,build', '--prefix', 'depth', '--format', '{p}|{f}', '--color', 'never')
    $server = New-HeadlessProcess $cargo ($arguments + $roleFlags)
    $client = New-HeadlessProcess $cargo $arguments
    $server.RedirectStandardOutput = $true
    $client.RedirectStandardOutput = $true
    $serverGraph = @(Invoke-LinuxCpuProcess $server 'Linux server Cargo tree')
    $clientGraph = @(Invoke-LinuxCpuProcess $client 'Linux client control Cargo tree')
    $graph = [ordered]@{ target = $target; server = $serverGraph; clientControlGraph = $clientGraph }
    try {
        $result = Assert-LiveRoleGraphs $root $serverGraph $clientGraph
        $graph.clientControl = $result.ClientControl
        $graph.typeOnly = $result.TypeOnly
    } finally {
        $graph | ConvertTo-Json -Depth 4
    }
    return
}

if ($Command -eq 'check-rust-worker') {
    $worker = "$roleDirectory/wreckshop-worker"
    if (!(Test-Path -LiteralPath $worker -PathType Leaf)) { throw 'Build the Linux worker before checking the Rust guest.' }
    $guestDir = "$data/target/guests"
    [void][IO.Directory]::CreateDirectory($guestDir)
    $module = "$guestDir/movement-rust.wasm"
    # Match the Windows direct Rust guest and use this installation's Wasm linker.
    $linkerPath = "$tools/rust/lib/rustlib/$target/bin/rust-lld"
    $arguments = @('--target', 'wasm32-unknown-unknown', '--crate-type', 'cdylib', '--edition', '2021',
        '-C', "linker=$linkerPath", '-C', 'opt-level=3', '-C', 'panic=abort', '-C', 'strip=symbols',
        '-C', 'link-arg=--no-entry', '-C', 'link-arg=--export-memory', '-C', 'link-arg=-z',
        '-C', 'link-arg=stack-size=4096', '-C', 'link-arg=--initial-memory=65536', '-C', 'link-arg=--max-memory=65536',
        "$root/addons/rust/movement/shared/src/bridge.rs", '-o', $module)
    Invoke-LinuxCpuProcess (New-HeadlessProcess "$tools/rust/bin/rustc" $arguments) 'Linux Rust guest compilation'
    $start = New-HeadlessProcess $worker @('--check-addon', 'direct', $module)
    $start.RedirectStandardOutput = $true
    $lines = @(Invoke-LinuxCpuProcess $start 'Linux Rust worker check' 600000)
    $lines
    $inventory = Import-PowerShellDataFile -LiteralPath "$root/tools/tests/expected.psd1"
    $cases = @(($inventory.Suites | Where-Object Id -CEQ 'worker-abi').Cases -cmatch '^[VR]\d+$')
    $expected = @("CASES $($cases -join ' ')", '16 accepted, 35 refused, 35 recovered',
        'PASS  ABI v2 movement, permissions, malformed inputs and recovery')
    if ($cases.Count -ne 51 -or ($lines -join "`n") -cne ($expected -join "`n")) {
        throw 'The Linux Rust worker check did not report the frozen case inventory and counts.'
    }
    Get-FileHash -LiteralPath $worker, $module | Format-List Hash, Path
    return
}

if ($Command -eq 'startup-blank') {
    $program = "$roleDirectory/wreckshop"
    if (!(Test-Path -LiteralPath $program -PathType Leaf)) { throw 'Build the server before the blank startup check.' }
    if (Test-Path -LiteralPath "$root/experiences/sandbox") { throw 'The blank fixture requires Sandbox to be absent.' }
    $start = New-HeadlessProcess $program @('--startup', $root, 'blank')
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = [Diagnostics.Process]::Start($start)
    try {
        $out = $process.StandardOutput.ReadToEndAsync()
        $errors = $process.StandardError.ReadToEndAsync()
        if (!$process.WaitForExit(60000)) {
            $process.Kill($true)
            $process.WaitForExit()
            throw 'Blank startup timed out.'
        }
        $actual = $out.GetAwaiter().GetResult()
        $stderr = $errors.GetAwaiter().GetResult()
        $expected = (Get-Content -LiteralPath "$root/experiences/blank/tests/expected/startup.txt") -join [char]10
        if ($process.ExitCode -ne 0 -or $stderr -or $actual -cne ($expected + [char]10)) {
            throw "Blank startup differed (exit $($process.ExitCode)). Stdout: $actual Stderr: $stderr"
        }
        Write-Output $actual.TrimEnd([char]10)
    } finally {
        $process.Dispose()
    }
    return
}

$verb = if ($Command.StartsWith('build-')) { 'build' } else { 'test' }
$package = switch ($Command) {
    { $_ -in 'build-server', 'test-server' } { 'wreckshop' }
    { $_ -in 'build-worker', 'test-worker' } { 'wreckshop-worker' }
    'test-world' { 'wreckshop-world' }
}
$arguments = @($verb, '--locked', '--offline', '--target', $target, '--target-dir', $targetDir, '-p', $package)
if ($package -eq 'wreckshop') { $arguments += $roleFlags }
Invoke-LinuxCpuProcess (New-HeadlessProcess $cargo $arguments) "Offline Cargo $verb for $package"
