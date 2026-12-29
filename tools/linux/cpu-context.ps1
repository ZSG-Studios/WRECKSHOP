# Shared offline environment, native pins and process lifecycle for Linux CPU commands.
$ErrorActionPreference = 'Stop'
if (!$IsLinux -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'Linux x64 is required.'
}
if (Test-Path Env:WRECKSHOP_VALIDATION_SLOT) { throw 'Linux CPU commands require the primary workspace.' }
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
    $start.Environment['TMPDIR'] = $temporary
    $start.Environment['TMP'] = $temporary
    $start.Environment['TEMP'] = $temporary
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
$temporary = "$data/tmp"
