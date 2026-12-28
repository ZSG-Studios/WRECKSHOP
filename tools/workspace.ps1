# Shared by setup, Cargo and the addon builders. Never persist an absolute checkout path.
# Load commands only from PowerShell itself. A module elsewhere could replace Get-FileHash.
$env:PSModulePath = "$PSHOME/Modules"
# Found before Invoke-InWorkspace changes Path. A toolchain folder could hold another git.
$gitProgram = (Get-Command git -CommandType Application -TotalCount 1 -ErrorAction Ignore).Source
$root = Split-Path -Parent $PSScriptRoot
$data = Join-Path $root '.data'
$pin = Import-PowerShellDataFile "$PSScriptRoot/windows/rust.psd1"
# Not $packages: PowerShell shows a caller's own variable of that name to every function here.
$toolPackages = Import-PowerShellDataFile "$PSScriptRoot/windows/packages.psd1"
$rust = "$data/tools/rust/$($pin.Version)-$($pin.Target)"
$paths = @{}
foreach ($key in $toolPackages.Keys) { $paths[$key] = "$data/tools/$($toolPackages[$key].Directory)" }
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

# Every file with one of these relative names in the folders above a path, nearest first.
function Get-FilesAbove([string] $Path, [string[]] $Names) {
    for ($folder = [IO.Directory]::GetParent($Path); $folder; $folder = $folder.Parent) {
        foreach ($name in $Names) {
            $file = Join-Path $folder.FullName $name
            if (Test-Path -LiteralPath $file) { $file }
        }
    }
}

# Cargo settings from outside the checkout. Cargo also reads every folder above it and CARGO_HOME.
# A worktree sits inside the main checkout, so that one file may stay while it equals its commit.
function Get-OutsideCargoConfigs([string] $Tree, [string] $CargoHome) {
    $git = & $gitProgram -C $Tree rev-parse --path-format=absolute --git-common-dir
    $shared = if (!$LASTEXITCODE) { Join-Path (Split-Path -Parent $git) '.cargo/config.toml' }
    $files = @(
        foreach ($name in 'config', 'config.toml') { "$CargoHome/$name" }
        # Without a suffix, this file would replace our own config.toml.
        "$Tree/.cargo/config"
    ) | Where-Object { Test-Path -LiteralPath $_ }
    foreach ($file in @($files) + @(Get-FilesAbove $Tree '.cargo/config', '.cargo/config.toml')) {
        if (!$file) { continue }
        if ($shared -and [IO.Path]::GetFullPath($file) -eq [IO.Path]::GetFullPath($shared)) {
            $main = Split-Path -Parent (Split-Path -Parent $shared)
            $committed = & $gitProgram -C $main rev-parse --verify --quiet 'HEAD:.cargo/config.toml'
            if ($committed -and (& $gitProgram -C $main hash-object -- .cargo/config.toml) -ceq $committed) { continue }
        }
        [IO.Path]::GetFullPath($file)
    }
}

function Assert-CargoArguments([string[]] $Arguments) {
    if ($Arguments -cmatch '^--config(=|$)') { throw 'Drop --config. It can replace the compiler or the linker.' }
    if ($Arguments -ccontains '--%') { throw 'Drop --%. PowerShell would pass on the rest of the line unread.' }
}

# Every Cargo start. Run it inside Invoke-InWorkspace, with windows/toolchain.ps1 loaded.
# Only tools/engine/suites.ps1 passes -Settings, which it writes itself. Cargo wants them first.
function Invoke-Cargo([string] $Cargo, [string[]] $Arguments, [string[]] $Settings) {
    Assert-CargoArguments $Arguments
    if ($IsWindows) { Assert-RecordedCompiler }
    $outside = @(Get-OutsideCargoConfigs $root $env:CARGO_HOME)
    if ($outside) { throw "Cargo would read settings from outside this checkout: $($outside -join ', ')" }
    if ($Settings) { $Arguments = $Settings + $Arguments }
    & $Cargo @Arguments
}

# A Cargo start that also writes to the compiler log. It passes the same checks as every other.
function Invoke-LoggedCargo([string[]] $Arguments) {
    Invoke-Cargo Invoke-Compiler (@("$rust/bin/cargo.exe") + $Arguments)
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

# Git's own folder, which goes first on Path so build scripts that ask for git by name get this one.
# A folder shared with other programs would put those before the pinned tools.
function Get-GitFolder {
    if (!$gitProgram) { throw 'Git is not on Path. Install Git for Windows.' }
    $folder = Split-Path -Parent $gitProgram
    $pinned = 'cargo', 'rustc', 'rustdoc', 'rust-lld', 'zig', 'zig-cc', 'zig-cxx', 'zig-ar', 'node', 'xmake', 'clang', 'dotnet'
    $shadows = @(Get-ChildItem -LiteralPath $folder -File -Force | Where-Object BaseName -in $pinned | ForEach-Object Name)
    if ($shadows) { throw "$folder holds $($shadows -join ', ') beside git, which would run before the pinned tools. Put a folder with only Git first on Path." }
    return $folder
}

function Invoke-InWorkspace([scriptblock] $Action, [switch] $TestAssets, [switch] $EngineSuite) {
    foreach ($dir in 'build','cache/cargo','tmp') {
        [void][IO.Directory]::CreateDirectory((Join-Path $data $dir))
    }
    $environment = @{
        CARGO_HOME = "$data/cache/cargo"
        CARGO_TARGET_DIR = "$data/build"
        TEMP = "$data/tmp"; TMP = "$data/tmp"; TMPDIR = "$data/tmp"
        # Wasmtime's build scripts write the commit they find into the worker, and Cargo does not rerun them
        # for a new one. Git stops looking here, so they use their crate version instead.
        GIT_CEILING_DIRECTORIES = "$root/engine"
    }
    if ($IsWindows) {
        $environment += @{
            Path = "$(Get-GitFolder);$data/tools/bin;$rust/bin;$rust/lib/rustlib/$($pin.Target)/bin;$($paths.zig);$($paths.node);$env:Path"
            ComSpec = "$([Environment]::SystemDirectory)\cmd.exe"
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
        $passedOn = '^(SystemRoot|windir|SystemDrive|PATHEXT|OS|NUMBER_OF_PROCESSORS|PROCESSOR_\w+|' +
            'COMPUTERNAME|USERNAME|USERDOMAIN|USERPROFILE|HOMEDRIVE|HOMEPATH|APPDATA|LOCALAPPDATA|PUBLIC|' +
            'ProgramData|ALLUSERSPROFILE|(Common)?Program(Files(\(x86\))?|W6432)|PSModulePath|' +
            '(HTTP|HTTPS|ALL|NO)_PROXY|CARGO_BUILD_JOBS|RUST_BACKTRACE|RUST_LOG)$'
        foreach ($name in [Environment]::GetEnvironmentVariables().Keys -notmatch $passedOn) {
            if (!$environment.ContainsKey($name)) { $environment[$name] = $null }
        }
    }
    if ($EngineSuite) {
        # Lightyear's tests would log more or less than in the reviewed runs.
        $environment.RUST_LOG = $null
        # For a Cargo that a test program starts, too. Nothing listens at the address, so any other download fails.
        $environment.CARGO_NET_OFFLINE = 'true'
        $environment.HTTPS_PROXY = 'http://127.0.0.1:9'
        foreach ($name in 'HTTP_PROXY', 'ALL_PROXY', 'NO_PROXY') { $environment[$name] = $null }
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
