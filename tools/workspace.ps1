# Shared by setup, Cargo and the addon builders. Never persist an absolute checkout path.
# Load commands only from PowerShell itself. A module elsewhere could replace Get-FileHash.
$env:PSModulePath = "$PSHOME/Modules"
# Found before Invoke-InWorkspace changes Path. A toolchain folder could hold another git.
$gitProgram = (Get-Command git -CommandType Application -TotalCount 1 -ErrorAction Ignore).Source
$root = Split-Path -Parent $PSScriptRoot
# This routes owned validation data; it is not filesystem access control for arbitrary code.
$script:ValidationComponentsReady = $false
$defaultData = Join-Path $root '.data'
$validationSlot = [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT', 'Process')
function Assert-ValidationDirectory([string] $Path, [switch] $AllowMissing) {
    $full = [IO.Path]::GetFullPath($Path)
    $parent = [IO.Path]::GetDirectoryName($full.TrimEnd([char[]]'\/'))
    if ($parent -and $parent -ine $full) { Assert-ValidationDirectory $parent -AllowMissing:$AllowMissing }
    try { $item = Get-Item -LiteralPath $full -Force -ErrorAction Stop }
    catch [System.Management.Automation.ItemNotFoundException] {
        if ($AllowMissing) { return }; throw
    }
    if (!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Validation data requires ordinary directories and ancestors.'
    }
}

function Assert-ValidationMain {
    if (!$IsWindows -or !$gitProgram) { throw 'Cannot verify Windows main validation source.' }
    $owner = & $gitProgram -C $root --no-optional-locks rev-parse --show-toplevel
    if ($LASTEXITCODE -or !$owner -or [IO.Path]::GetFullPath($owner) -ine [IO.Path]::GetFullPath($root)) {
        throw 'Validation source must be its owning checkout.'
    }
    $branch = & $gitProgram -C $root --no-optional-locks symbolic-ref -q HEAD
    if ($LASTEXITCODE -or $branch -cne 'refs/heads/main') { throw 'Validation requires local main.' }
}

function New-ValidationSlot([string] $Label, [string] $Phase) {
    if ($Label.Length -gt 24 -or $Label -cnotmatch '\A[a-z][a-z0-9]*(?:-[a-z0-9]+)*\z' -or
        $Phase -cnotin @('empty','cache-only','missing-archive')) { throw 'Invalid validation allocation request.' }
    if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process')) {
        throw 'Allocate without an active validation slot.'
    }
    Assert-ValidationMain
    $parent = Join-Path $defaultData 'tmp'
    $destination = Join-Path $parent "validation-$Label"
    Assert-ValidationDirectory $parent -AllowMissing
    try { $existing = Get-Item -LiteralPath $destination -Force -ErrorAction Stop }
    catch [System.Management.Automation.ItemNotFoundException] { $existing = $null }
    if ($existing) { throw 'Validation slot already exists; preserve it and choose a fresh label.' }
    foreach ($folder in $defaultData, $parent) {
        Assert-ValidationDirectory $folder -AllowMissing
        [void][IO.Directory]::CreateDirectory($folder)
        Assert-ValidationDirectory $folder
    }
    [void](New-Item -ItemType Directory -Path $destination -ErrorAction Stop)
    Assert-ValidationDirectory $destination
    $rootBytes = [Text.Encoding]::UTF8.GetBytes([IO.Path]::GetFullPath($root).ToUpperInvariant())
    $ownerHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($rootBytes))
    $registration = [ordered]@{schema=1;slot=$Label;ownerRootSha256=$ownerHash;phase=$Phase} | ConvertTo-Json
    $stream = [IO.File]::Open((Join-Path $destination '.validation-slot.json'),[IO.FileMode]::CreateNew)
    try { $bytes = [Text.UTF8Encoding]::new($false).GetBytes($registration); $stream.Write($bytes, 0, $bytes.Length) }
    finally { $stream.Dispose() }
    "Allocated validation-$Label for $Phase; no tools or caches seeded."
}
function Assert-ValidationEntryDirectories {
    if ($null -eq $validationSlot) { return }
    Assert-ValidationDirectory $data
    # Fixed entry points only. Fresh allocation/seed provenance replaces a full resurvey.
    foreach ($relative in @(
        'tools','tools/bin','build','build/xmake','tmp','tmp/run-claims',
        'cache','cache/downloads','cache/cargo','cache/cargo/registry','cache/cargo/git',
        'cache/xmake','cache/zig','cache/zig/global','cache/zig/local','cache/dotnet',
        'cache/nuget','cache/nuget/packages','cache/nuget/http','cache/nuget/plugins',
        'logs','testing','validation','exports'
    )) { Assert-ValidationDirectory (Join-Path $data $relative) -AllowMissing }
    # When called after initialization, check the exact recorded component entry paths too.
    $componentEntries = if ($script:ValidationComponentsReady) { @($rust) + @($paths.Values) } else { @() }
    foreach ($folder in $componentEntries) {
        if (!$folder) { continue }
        Assert-ValidationDirectory $folder -AllowMissing
        foreach ($suffix in '.partial','.replaced') {
            try { $leftover = Get-Item -LiteralPath "$folder$suffix" -Force -ErrorAction Stop }
            catch [System.Management.Automation.ItemNotFoundException] { continue }
            throw 'Unfinished validation installation is preserved; use a new approved slot.'
        }
    }
}
if ($null -eq $validationSlot) {
    $data = $defaultData
} else {
    if ($validationSlot.Length -gt 24 -or $validationSlot -cnotmatch '\A[a-z][a-z0-9]*(?:-[a-z0-9]+)*\z') {
        throw 'WRECKSHOP_VALIDATION_SLOT must be a short lower-case label, never a path.'
    }
    Assert-ValidationMain
    $parent = Join-Path $defaultData 'tmp'
    $data = [IO.Path]::GetFullPath((Join-Path $parent "validation-$validationSlot"))
    $expectedParent = [IO.Path]::GetFullPath($parent)
    if ([IO.Path]::GetDirectoryName($data) -ine $expectedParent) { throw 'Validation data escaped its fixed parent.' }
    # The owning validation runner preallocates a NEW slot and seeds only its reviewed phase.
    # A nested wrapper may reuse that registered slot; it must never allocate/reuse an unknown one.
    Assert-ValidationDirectory $data
    $registrationPath = Join-Path $data '.validation-slot.json'
    $registrationFile = Get-Item -LiteralPath $registrationPath -Force -ErrorAction Stop
    if ($registrationFile.PSIsContainer -or $registrationFile.LinkType -or
        ($registrationFile.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $registrationFile.Length -gt 4096) {
        throw 'Validation slot registration must be a small ordinary independent file.'
    }
    $registration = [Text.UTF8Encoding]::new($false, $true).GetString([IO.File]::ReadAllBytes($registrationPath)) | ConvertFrom-Json
    $rootBytes = [Text.Encoding]::UTF8.GetBytes([IO.Path]::GetFullPath($root).ToUpperInvariant())
    $ownerHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($rootBytes))
    $registrationKeys = @($registration.PSObject.Properties.Name)
    if ($registrationKeys.Count -ne 4 -or @('schema','slot','ownerRootSha256','phase' | Where-Object { $_ -cnotin $registrationKeys }).Count -or
        $registration.schema -isnot [long] -and $registration.schema -isnot [int]) {
        throw 'Validation slot registration shape differs.'
    }
    if ($registration.schema -ne 1 -or $registration.slot -isnot [string] -or $registration.slot -cne $validationSlot -or
        $registration.ownerRootSha256 -isnot [string] -or $registration.ownerRootSha256 -cne $ownerHash -or
        $registration.phase -isnot [string] -or $registration.phase -cnotin @('empty','cache-only','missing-archive')) {
        throw 'Validation slot is not registered to this main source and approved phase.'
    }
    Assert-ValidationEntryDirectories
}
# The selected-data workflow is deliberately narrower than ordinary ws commands.
function Assert-ValidationXmakeArguments([string[]] $Arguments) {
    if ($null -eq $validationSlot) { return }
    if ($Arguments.Count -eq 2 -and $Arguments[0] -ceq '--offline' -and
        $Arguments[1] -cin @('test-live-variants','test-live-fixtures')) { return }
    $positional = [Collections.Generic.List[string]]::new()
    for ($i = 0; $i -lt $Arguments.Count; $i++) {
        $arg = $Arguments[$i]
        if ($arg -cin @('--offline','--rebuild')) { continue }
        if ($arg -cmatch '\A--(?:language|label|keep)=.+\z') { continue }
        if ($arg -cin @('--language','--label','--keep')) {
            $i++; if ($i -ge $Arguments.Count -or !$Arguments[$i]) { throw 'Missing validation option value.' }
            continue
        }
        if ($arg.StartsWith('-')) { throw 'Unsupported option in validation-slot workflow.' }
        $positional.Add($arg)
    }
    $allowed = @('setup','doctor','layout','build','test','catalog','check','check-addon','startup')
    if (!$positional.Count -or $positional.Count -gt 2 -or $positional[0] -cnotin $allowed) {
        throw 'Unsupported command in validation-slot workflow.'
    }
    if ($positional.Count -eq 2 -and $positional[0] -cnotin @('catalog','check-addon','startup')) {
        throw 'Unexpected validation command subject.'
    }
}
# Direct launcher use cannot bypass the ws allowlist. Setup imports through setup.ps1.
if ($null -ne $validationSlot -and $MyInvocation.ScriptName -and
    [IO.Path]::GetFullPath($MyInvocation.ScriptName) -ieq (Join-Path $root 'tools/wreckshop.ps1') -and
    $Command -cnotin @('doctor','list','layout','build','test','check','startup')) {
    throw 'Unsupported direct launcher command in validation-slot workflow.'
}
$pin = Import-PowerShellDataFile "$PSScriptRoot/windows/rust.psd1"
# Not $packages: PowerShell shows a caller's own variable of that name to every function here.
$toolPackages = Import-PowerShellDataFile "$PSScriptRoot/windows/packages.psd1"
$rust = "$data/tools/rust/$($pin.Version)-$($pin.Target)"
$paths = @{}
foreach ($key in $toolPackages.Keys) { $paths[$key] = "$data/tools/$($toolPackages[$key].Directory)" }
$script:ValidationComponentsReady = $true
if ($null -ne $validationSlot) { Assert-ValidationEntryDirectories }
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
    if ($null -ne $validationSlot) {
        for ($index = 0; $index -lt $Arguments.Count; $index++) {
            $arg = $Arguments[$index]
            if ($arg -cmatch '\A(?:--(?:target-dir|build-dir|artifact-dir|out-dir|lockfile-path)(?:=|\z)|-C(?:.|\z))') {
                throw 'Validation Cargo output and working-directory overrides are forbidden.'
            }
            if ($arg -cmatch '\A--manifest-path(?:=(.*))?\z') {
                if ($arg -ceq '--manifest-path') {
                    $index++; if ($index -ge $Arguments.Count) { throw 'Missing manifest argument.' }
                    $manifest = $Arguments[$index]
                } else { $manifest = $Matches[1] }
                if (!$manifest -or [IO.Path]::GetFullPath($manifest, $root) -ine (Join-Path $root 'Cargo.toml')) {
                    throw 'Validation Cargo must use the main workspace manifest.'
                }
            }
        }
    }
    if ($Arguments -cmatch '^--config(=|$)') { throw 'Drop --config. It can replace the compiler or the linker.' }
    if ($Arguments -ccontains '--%') { throw 'Drop --%. PowerShell would pass on the rest of the line unread.' }
}

# Every Cargo start. Run it inside Invoke-InWorkspace, with windows/toolchain.ps1 loaded.
function Invoke-Cargo([string] $Cargo, [string[]] $Arguments) {
    Assert-CargoArguments $Arguments
    if ($IsWindows) { Assert-RecordedCompiler }
    $outside = @(Get-OutsideCargoConfigs $root $env:CARGO_HOME)
    if ($outside) { throw "Cargo would read settings from outside this checkout: $($outside -join ', ')" }
    & $Cargo @Arguments
}

# A Cargo start that also writes to the compiler log. It passes the same checks as every other.
function Invoke-LoggedCargo([string[]] $Arguments) {
    Invoke-Cargo Invoke-Compiler (@("$rust/bin/cargo.exe") + $Arguments)
}

# Invoke-Compiler with a wall-clock limit, so a hung program fails the run instead of stalling it.
function Invoke-Bounded([int] $Seconds, [string] $Executable, [string[]] $Arguments,
    [Collections.IDictionary] $Observation = $null) {
    $name = [IO.Path]::GetFileName($Executable)
    $start = [Diagnostics.ProcessStartInfo]::new($Executable)
    $start.UseShellExecute = $false
    if ($null -ne $validationSlot) { $start.CreateNoWindow = $true }
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    foreach ($argument in $Arguments) { $start.ArgumentList.Add($argument) }
    if ($compilerLog) { "$Executable $($Arguments -join ' ')" | Add-Content -LiteralPath $compilerLog }
    $process = [Diagnostics.Process]::Start($start)
    try {
        if ($null -ne $Observation -and $null -ne $process) { $Observation.started = 1 }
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

function Invoke-InWorkspace([scriptblock] $Action, [switch] $TestAssets, [switch] $ToolBootstrap) {
    $workspaceDirectories = if ($ToolBootstrap) { @('tmp') } else { @('build','cache/cargo','tmp') }
    foreach ($dir in $workspaceDirectories) {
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
    if ($null -ne $validationSlot) {
        Assert-ValidationEntryDirectories
        $environment.WRECKSHOP_VALIDATION_SLOT = $validationSlot
        $environment.XMAKE_GLOBALDIR = "$data/cache/xmake"
        $environment.XMAKE_CONFIGDIR = "$data/build/xmake"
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
        if ($null -ne $validationSlot) {
            # No ambient/default project tool path may become a fallback in this mode.
            $environment.Path = @(
                (Get-GitFolder), "$data/tools/bin", "$rust/bin", "$rust/lib/rustlib/$($pin.Target)/bin",
                $paths.zig, $paths.node, $PSHOME, [Environment]::SystemDirectory, $env:SystemRoot
            ) -join ';'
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
    if ($TestAssets) {
        if (!$testAssetsPath) {
            $testRun = New-RunId ([DateTime]::UtcNow) 'workspace/test'
            $testAssetsPath = "$data/testing/workspace/test/$testRun"
        }
        if ($null -ne $validationSlot) {
            $asset = [IO.Path]::GetFullPath($testAssetsPath)
            $testingPrefix = [IO.Path]::GetFullPath((Join-Path $data 'testing')) + [IO.Path]::DirectorySeparatorChar
            if (!$asset.StartsWith($testingPrefix, [StringComparison]::OrdinalIgnoreCase)) {
                throw 'Validation test assets must stay under the selected testing tree.'
            }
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
