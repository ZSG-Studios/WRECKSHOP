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
            CARGO_TARGET_X86_64_PC_WINDOWS_GNULLVM_LINKER = "$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe"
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
        # Build tools read far too many settings to name the bad ones, so pass on only these:
        # Windows itself, proxies for downloads, the job count and diagnostics.
        $passedOn = '^(SystemRoot|windir|SystemDrive|ComSpec|PATHEXT|OS|NUMBER_OF_PROCESSORS|PROCESSOR_\w+|' +
            'COMPUTERNAME|USERNAME|USERDOMAIN|USERPROFILE|HOMEDRIVE|HOMEPATH|APPDATA|LOCALAPPDATA|PUBLIC|' +
            'ProgramData|ALLUSERSPROFILE|(Common)?Program(Files(\(x86\))?|W6432)|PSModulePath|' +
            '(HTTP|HTTPS|ALL|NO)_PROXY|CARGO_BUILD_JOBS|RUST_BACKTRACE|RUST_LOG)$'
        foreach ($name in [Environment]::GetEnvironmentVariables().Keys -notmatch $passedOn) {
            if (!$environment.ContainsKey($name)) { $environment[$name] = $null }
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
            [Environment]::SetEnvironmentVariable($name, ($environment[$name] ?? [NullString]::Value), 'Process')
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
