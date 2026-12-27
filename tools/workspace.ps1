# Shared by setup, Cargo and the addon builders. Never persist an absolute checkout path.
$root = Split-Path -Parent $PSScriptRoot
$data = Join-Path $root '.data'
$pin = Import-PowerShellDataFile "$PSScriptRoot/windows/rust.psd1"
$packages = Import-PowerShellDataFile "$PSScriptRoot/windows/packages.psd1"
$rust = "$data/tools/rust/$($pin.Version)-$($pin.Target)"
$paths = @{}
foreach ($key in $packages.Keys) { $paths[$key] = "$data/tools/$($packages[$key].Directory)" }
. "$PSScriptRoot/runs.ps1"

function Invoke-Compiler([string] $Executable) {
    if ($compilerLog) {
        "$Executable $($args -join ' ')" | Add-Content -LiteralPath $compilerLog
        & $Executable @args 2>&1 | Tee-Object -FilePath $compilerLog -Append | Out-Host
    } else {
        & $Executable @args | Out-Host
    }
    if ($LASTEXITCODE) {
        if ($receipt) { $receipt.exitCode = $LASTEXITCODE }
        throw "$([IO.Path]::GetFileName($Executable)) failed with code $LASTEXITCODE"
    }
}

# Invoke-Compiler with a wall-clock limit, so a hung program fails the run instead of stalling it.
function Invoke-Bounded([int] $Seconds, [string] $Executable, [string[]] $Arguments) {
    $name = [IO.Path]::GetFileName($Executable)
    $start = [Diagnostics.ProcessStartInfo]::new($Executable)
    $start.UseShellExecute = $false
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    foreach ($argument in $Arguments) { $start.ArgumentList.Add($argument) }
    if ($compilerLog) { "$Executable $($Arguments -join ' ')" | Add-Content -LiteralPath $compilerLog }
    $process = [Diagnostics.Process]::Start($start)
    try {
        $output = $process.StandardOutput.ReadToEndAsync()
        $errors = $process.StandardError.ReadToEndAsync()
        $finished = $process.WaitForExit($Seconds * 1000)
        if (!$finished) { $process.Kill($true); $process.WaitForExit() }
        foreach ($text in $output.GetAwaiter().GetResult(), $errors.GetAwaiter().GetResult()) {
            if (!$text) { continue }
            if ($compilerLog) { $text.TrimEnd() | Add-Content -LiteralPath $compilerLog }
            $text.TrimEnd() | Out-Host
        }
        if (!$finished) { throw "$name did not finish within $Seconds seconds and was stopped" }
        if ($process.ExitCode) {
            if ($receipt) { $receipt.exitCode = $process.ExitCode }
            throw "$name failed with code $($process.ExitCode)"
        }
    } finally { $process.Dispose() }
}

function Invoke-InWorkspace([scriptblock] $Action, [switch] $TestAssets) {
    foreach ($dir in 'build','cache/cargo','tmp') {
        [void][IO.Directory]::CreateDirectory((Join-Path $data $dir))
    }
    $environment = @{
        CARGO_HOME = "$data/cache/cargo"
        CARGO_TARGET_DIR = "$data/build"
        TEMP = "$data/tmp"; TMP = "$data/tmp"; TMPDIR = "$data/tmp"
    }
    if ($IsWindows) {
        $environment += @{
            Path = "$data/tools/bin;$rust/bin;$rust/lib/rustlib/$($pin.Target)/bin;$($paths.zig);$($paths.node);$env:Path"
            RUSTC = "$rust/bin/rustc.exe"
            RUSTDOC = "$rust/bin/rustdoc.exe"
            ZIG_LIB_DIR = "$($paths.zig)/lib"
            ZIG_GLOBAL_CACHE_DIR = "$data/cache/zig/global"
            ZIG_LOCAL_CACHE_DIR = "$data/cache/zig/local"
            CC_x86_64_pc_windows_gnullvm = "$data/tools/bin/zig-cc.exe"
            CXX_x86_64_pc_windows_gnullvm = "$data/tools/bin/zig-cxx.exe"
            AR_x86_64_pc_windows_gnullvm = "$data/tools/bin/zig-ar.exe"
            # Keep debug undefined-behavior checks when Rust performs the final link.
            CFLAGS_x86_64_pc_windows_gnullvm = '-fsanitize-trap=undefined'
            CXXFLAGS_x86_64_pc_windows_gnullvm = '-fsanitize-trap=undefined'
            ODIN_ROOT = $paths.odin
            DOTNET_ROOT = $paths.dotnet
            DOTNET_CLI_HOME = "$data/cache/dotnet"
            DOTNET_CLI_TELEMETRY_OPTOUT = '1'
            DOTNET_GENERATE_ASPNET_CERTIFICATE = 'false'
            DOTNET_SKIP_FIRST_TIME_EXPERIENCE = '1'
            DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE = '1'
            DOTNET_ADD_GLOBAL_TOOLS_TO_PATH = 'false'
            DOTNET_CLI_USE_MSBUILD_SERVER = '0'
            DOTNET_NOLOGO = '1'
            MSBuildEnableWorkloadResolver = 'false'
            NUGET_PACKAGES = "$data/cache/nuget/packages"
            NUGET_HTTP_CACHE_PATH = "$data/cache/nuget/http"
            NUGET_PLUGINS_CACHE_PATH = "$data/cache/nuget/plugins"
            NUGET_SCRATCH = "$data/tmp"
        }
    }
    if ($TestAssets) {
        if (!$testAssetsPath) {
            $testRun = New-RunId ([DateTime]::UtcNow) 'workspace/test'
            $testAssetsPath = "$data/testing/workspace/test/$testRun"
        }
        $environment.BEVY_ASSET_ROOT = $testAssetsPath
        [void][IO.Directory]::CreateDirectory($environment.BEVY_ASSET_ROOT)
    }
    $previous = @{}
    Push-Location -LiteralPath $root
    try {
        foreach ($name in $environment.Keys) {
            $previous[$name] = [Environment]::GetEnvironmentVariable($name)
            [Environment]::SetEnvironmentVariable($name, $environment[$name], 'Process')
        }
        & $Action
    } finally {
        foreach ($name in $previous.Keys) {
            # PowerShell converts an ordinary $null string argument to an empty string.
            $value = $previous[$name] ?? [NullString]::Value
            [Environment]::SetEnvironmentVariable($name, $value, 'Process')
        }
        Pop-Location
    }
}
