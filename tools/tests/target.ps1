#Requires -Version 7.2
# Prove that Windows uses only the pinned LLVM tools. -Source skips what needs a finished build.
# -Work points each helper at the folder where it takes cases and leaves results.
param([switch] $Source, [string] $Work)
$ErrorActionPreference = 'Stop'
$toolsDirectory = Split-Path -Parent $PSScriptRoot
. "$toolsDirectory/discovery.ps1"
. "$toolsDirectory/workspace.ps1"
. "$toolsDirectory/windows/toolchain.ps1"
. "$toolsDirectory/windows/target.ps1"
. "$toolsDirectory/windows/archives.ps1"
$inventory = Get-Inventory

$files = @(git -C $root ls-files --cached --others --exclude-standard)
if ($LASTEXITCODE -or !$files) { throw 'Cannot list the source files.' }
# A removed tool remains in the index until the owner stages its deletion.
# Inspect the working tree, just as we do for new and edited tools.
$deleted = @(git -C $root ls-files --deleted -- tools)
if ($LASTEXITCODE) { throw 'Cannot list removed tools.' }
if ($deleted) { $files = @($files | Where-Object { $_ -cnotin $deleted }) }
$subset = @($files | Where-Object { $_ -like 'tools/*' -or $_ -like '.cargo/*' })
$fixtureParent = [IO.Directory]::CreateDirectory("$data/tmp").FullName
$fixture = if ($Work) { $Work } else { Join-Path $fixtureParent "target-$([guid]::NewGuid().ToString('N'))" }

function Assert-Findings([string[]] $Actual, [string[]] $Expected) {
    $difference = Compare-Object @($Expected | Where-Object { $_ }) @($Actual | Where-Object { $_ }) -CaseSensitive
    if ($difference) { throw ($difference | Out-String -Width 300) }
}

# A copy of the tooling with one text replaced.
function Edit-Tooling([string] $Copy, [string] $File, [string] $Old, [string] $New) {
    foreach ($path in $subset) {
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent "$Copy/$path"))
        [IO.File]::Copy("$root/$path", "$Copy/$path")
    }
    $text = [IO.File]::ReadAllText("$Copy/$File")
    if (!$text.Contains($Old)) { throw "$File lacks $Old" }
    [IO.File]::WriteAllText("$Copy/$File", $text.Replace($Old, $New))
}

# A recorded folder shaped like the pinned Zig.
function New-Tool([string] $Folder) {
    [void][IO.Directory]::CreateDirectory("$Folder/lib/libc")
    foreach ($name in 'zig.exe', 'lib/libc/advapi32.def') { [IO.File]::WriteAllText("$Folder/$name", $name) }
    Write-ToolRecord $Folder 'pins'
}

# The smallest 64-bit program with the given imports. The compiler plays no part in it.
function New-Program([string] $Path, [int] $Flags, [string[]] $Imports, [string[]] $Delayed, [long] $Stack = 0x800000, [int] $Machine = 0x8664) {
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $Path))
    $image = [byte[]]::new(0x1000)
    $put = { param($at, $value) [BitConverter]::GetBytes($value).CopyTo($image, $at) }
    & $put 0 ([uint16]0x5a4d); & $put 0x3c 0x40; & $put 0x40 0x4550
    & $put 0x44 ([uint16]$Machine); & $put 0x46 ([uint16]1); & $put 0x54 ([uint16]240); & $put 0x56 ([uint16]0x22)
    & $put 0x58 ([uint16]0x20b); & $put 0x78 0x1000; & $put 0x7c 0x200; & $put 0x90 0x2000; & $put 0x94 0x200
    & $put 0x9c ([uint16]3); & $put 0x9e ([uint16]$Flags); & $put 0xa0 ([long]$Stack); & $put 0xc4 16
    # One section at address 0x1000: import table, delay-import table, then names.
    & $put 0x150 0xe00; & $put 0x154 0x1000; & $put 0x158 0xe00; & $put 0x15c 0x200; & $put 0x16c 0x40000040
    $name = 0x600
    foreach ($table in @(0xd0, 0x200, 20, 12, $Imports), @(0x130, 0x400, 32, 4, $Delayed)) {
        $directory, $entry, $size, $field, $libraries = $table
        if (!$libraries) { continue }
        & $put $directory ($entry + 0xe00); & $put ($directory + 4) (($libraries.Count + 1) * $size)
        foreach ($library in $libraries) {
            if ($size -eq 32) { & $put $entry 1 }
            & $put ($entry + $field) ($name + 0xe00)
            [Text.Encoding]::ASCII.GetBytes($library).CopyTo($image, $name)
            $entry += $size; $name += $library.Length + 1
        }
    }
    [IO.File]::WriteAllBytes($Path, $image)
}
$runtime = 'KERNEL32.dll', 'api-ms-win-crt-runtime-l1-1-0.dll'

# A library beside the programs in $Copy, and the same file where it comes from. `. Use-Sources $copy` points the check there.
function Use-Sources([string] $Copy) { $root, $data, $rust = "$Copy/tree", "$Copy/data", "$Copy/rust" }
function New-Library([string] $Copy, [string] $Name, [int] $Flags, [string[]] $Imports) {
    $source = switch -Wildcard ($Name) {
        'std-*' { "$Copy/rust/lib/rustlib/$($pin.Target)/lib/$Name" }
        'steam_api64.dll' { "$Copy/data/cache/cargo/registry/src/index/steamworks-sys-1.2.3/lib/steam/redistributable_bin/win64/$Name" }
        'bevy_dylib.dll' { "$Copy/build/bevy_dylib/0123456789abcdef/out/$Name" }
    }
    New-Program $source $Flags $Imports
    Copy-Item -LiteralPath $source -Destination "$Copy/$Name"
    Add-File "$Copy/tree/Cargo.lock" "[[package]]`nname = `"steamworks-sys`"`nversion = `"1.2.3`"`n"
    [void][IO.Directory]::CreateDirectory("$Copy/rust")
    Write-ToolRecord "$Copy/rust" 'pins'
}
# The same file with other bytes at one place.
function Edit-Bytes([string] $Path, [int] $At, [byte[]] $Bytes) {
    $image = [IO.File]::ReadAllBytes($Path)
    $Bytes.CopyTo($image, $At)
    [IO.File]::WriteAllBytes($Path, $image)
}
$libraries = 'std-0123456789abcdef.dll', 'steam_api64.dll', 'bevy_dylib.dll'

# Settings that could replace a tool, a flag, a library or the target, then one no tool knows.
$inherited = 'RUSTFLAGS', 'CARGO_ENCODED_RUSTFLAGS', 'RUSTC_WRAPPER', 'RUSTC_WORKSPACE_WRAPPER', 'CARGO_BUILD_TARGET',
    'CARGO_BUILD_RUSTFLAGS', 'CARGO_BUILD_RUSTC_WRAPPER', 'CARGO_TARGET_X86_64_PC_WINDOWS_GNULLVM_RUSTFLAGS',
    'CC', 'CXX', 'AR', 'CFLAGS', 'CXXFLAGS', 'TARGET_CC', 'HOST_CC', 'CC_x86_64-pc-windows-gnullvm',
    'CXX_x86_64-pc-windows-gnullvm', 'AR_x86_64-pc-windows-gnullvm',
    'CPATH', 'C_INCLUDE_PATH', 'CPLUS_INCLUDE_PATH', 'STEAM_SDK_LOCATION',
    'LINK', '_LINK_', 'ZIG_LIBC', 'CCC_OVERRIDE_OPTIONS', 'CRATE_CC_NO_DEFAULTS', 'NIX_CFLAGS_COMPILE', 'LLD_REPRODUCE',
    'RUSTC_BOOTSTRAP', 'CARGO_PROFILE_DEV_PANIC', 'ICU4X_DATA_DIR', 'WINAPI_NO_BUNDLED_LIBRARIES', 'NODE_OPTIONS',
    'WRECKSHOP_UNLISTED_SETTING'
# Settings the tools need from the machine or the developer.
$passedOn = 'SystemRoot', 'PATHEXT', 'USERPROFILE', 'LOCALAPPDATA', 'ProgramFiles(x86)',
    'HTTPS_PROXY', 'CARGO_BUILD_JOBS', 'RUST_BACKTRACE', 'RUST_LOG'
# Settings the workspace replaces, with the value it must give them.
$replaced = @{
    CARGO_TARGET_X86_64_PC_WINDOWS_GNULLVM_LINKER = "$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe"
    ComSpec = "$([Environment]::SystemDirectory)\cmd.exe"
    GIT_CEILING_DIRECTORIES = "$root/engine"
}

function Invoke-Git([string] $Path) {
    git -C $Path -c core.autocrlf=false -c user.name=control -c user.email=control@example.invalid @args 2>&1 | Out-Null
    if ($LASTEXITCODE) { throw "git $args failed in $Path" }
}

# A main checkout with a worktree in .data/tmp, like ours, and one empty CARGO_HOME.
function New-Checkout([string] $Copy) {
    foreach ($folder in 'main/.cargo', 'home') { [void][IO.Directory]::CreateDirectory("$Copy/$folder") }
    [IO.File]::WriteAllText("$Copy/main/.cargo/config.toml", "[build]`n")
    Invoke-Git "$Copy/main" init -q
    Invoke-Git "$Copy/main" add -A
    Invoke-Git "$Copy/main" commit -q -m control
    Invoke-Git "$Copy/main" worktree add -q --detach "$Copy/main/.data/tmp/tree"
}

# The refused files inside this case. The real checkouts above the fixture are not part of it.
function Get-RefusedConfigs([string] $Copy, [string] $Tree = "$Copy/main/.data/tmp/tree") {
    $top = [IO.Path]::GetFullPath($Copy)
    Get-OutsideCargoConfigs $Tree "$Copy/home" | Where-Object { $_.StartsWith($top) } |
        ForEach-Object { $_.Substring($top.Length + 1).Replace('\', '/') }
}

function Edit-File([string] $Path, [string] $Old, [string] $New) {
    $text = [IO.File]::ReadAllText($Path)
    if (!$text.Contains($Old)) { throw "$Path lacks $Old" }
    [IO.File]::WriteAllText($Path, $text.Replace($Old, $New))
}

function Add-File([string] $Path, [string] $Text = '') {
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $Path))
    [IO.File]::WriteAllText($Path, $Text)
}

# In the copy, Cargo's one start reports a message instead. Only configs inside this case count.
function Edit-CargoStart([string] $Copy, [string] $Message) {
    Edit-Tooling "$Copy/tree" 'tools/workspace.ps1' '& $Cargo @Arguments' "throw `"$Message`""
    Limit-OutsideConfigs $Copy
}

# The copy lies inside real checkouts, whose configs do not count here.
function Limit-OutsideConfigs([string] $Copy) {
    $workspace = "$Copy/tree/tools/workspace.ps1"
    $all = 'Get-OutsideCargoConfigs $root $env:CARGO_HOME'
    $text = [IO.File]::ReadAllText($workspace)
    if (!$text.Contains($all)) { throw "tools/workspace.ps1 lacks $all" }
    $mine = "$all | Where-Object { `$_.StartsWith('$([IO.Path]::GetFullPath($Copy))') }"
    [IO.File]::WriteAllText($workspace, $text.Replace($all, $mine))
}

# Small stand-ins for the compilers in the copy, recorded as setup would.
function Add-Toolchain([string] $Copy) {
    $installed = "$Copy/tree/$([IO.Path]::GetRelativePath($root, $rust))"
    foreach ($file in "$installed/bin/cargo.exe", "$installed/bin/rustc.exe", "$installed/lib/libcore.rlib",
        "$installed/lib/rustlib/$($pin.Target)/bin/rust-lld.exe", "$Copy/tree/.data/tools/bin/zig-cc.exe", "$Copy/tree/$([IO.Path]::GetRelativePath($root, $paths.zig))/zig.exe") {
        Add-File $file (Split-Path -Leaf $file)
    }
    Write-ToolRecord $installed (Get-RustPins)
    Write-ToolRecord "$Copy/tree/.data/tools/bin" (Get-ShimPins)
    return $installed
}

function New-Toolchain([string] $Copy) {
    Edit-CargoStart $Copy 'cargo started'
    Add-Toolchain $Copy
}

# What tools/cargo.ps1 in the copy says to each command line.
function Get-CargoAnswers([string] $Copy, [string[]] $Commands) {
    $script = $Commands | ForEach-Object { "try { & '$Copy/tree/tools/cargo.ps1' $_ } catch { [Console]::WriteLine(`$_.Exception.Message) }" }
    pwsh -NoProfile -Command ($script -join "`n")
}
# What the Rust guest build says. It calls rustc without Cargo.
# Build-Addons itself, since its own names must not hide the pins.
function Get-GuestAnswer([string] $Copy) {
    $rust = "$Copy/tree/$([IO.Path]::GetRelativePath($root, $rust))"
    $data = "$Copy/tree/.data"
    $startedAt = [DateTime]::UtcNow
    $runId = 'guest'
    $matrixPaths = Get-RunPaths 'workspace/addons'
    $package = @($inventory.Packages | Where-Object Id -ceq 'movement-rust')
    $target = @((Import-PowerShellDataFile "$toolsDirectory/addons/catalog.psd1").Targets | Where-Object Id -ceq 'rust')
    . "$toolsDirectory/addons/build.ps1"
    function Invoke-Compiler { throw 'started' }
    $result = Build-Addons -Packages $package -Targets $target -Inventory $inventory 6> $null
    $receipt = Get-Content -LiteralPath "$($matrixPaths.validation)/$($result.receipt)" -Raw | ConvertFrom-Json
    if ($receipt.stage -cne 'build') { "stopped at $($receipt.stage)" }
    $receipt.error
}
# Every line in tools/ where a command word or a string names rustc or cargo, or reads RUSTC.
# PowerShell's parser finds them, so comments never count and a start in any position does.
function Get-RustStarts([string] $Root, [string[]] $Files) {
    # These two name them only to build controls.
    $controls = 'tools/tests/discovery.ps1', 'tools/tests/target.ps1'
    foreach ($file in $Files | Where-Object { $_ -like 'tools/*.ps1' -and $_ -cnotin $controls }) {
        $errors = $null
        $tree = [Management.Automation.Language.Parser]::ParseFile("$Root/$file", [ref] $null, [ref] $errors)
        if ($errors) { throw "$file does not parse: $($errors[0].Message)" }
        $lines = @(Get-Content -LiteralPath "$Root/$file")
        $named = $tree.FindAll({ param($node)
                if ($node -is [Management.Automation.Language.VariableExpressionAst]) { return $node.VariablePath.UserPath -ieq 'env:RUSTC' }
                # A property called Cargo names no program.
                if ($node.Parent -is [Management.Automation.Language.MemberExpressionAst] -and $node.Parent.Member -eq $node) { return $false }
                ($node -is [Management.Automation.Language.StringConstantExpressionAst] -or
                    $node -is [Management.Automation.Language.ExpandableStringExpressionAst]) -and
                    $node.Value -match '(?i)(^|[\\/])(cargo|rustc)(\.exe)?$' }, $true)
        foreach ($number in $named | ForEach-Object { $_.Extent.StartLineNumber } | Sort-Object -Unique) {
            "${file}: $($lines[$number - 1].Trim())"
        }
    }
}
# Written by hand. Cargo starts only through Invoke-Cargo. rustc starts after the compiler check:
# direct.ps1 asks just before it, Get-ToolVersion and doctor check for themselves, and setup
# compiles its wrapper before there is a record to check.
$rustStarts = @(
    'tools/addons/build.ps1: Get-ToolVersion "$rust/bin/rustc.exe" ''--version'''
    'tools/addons/direct.ps1: Invoke-Compiler "$rust/bin/rustc.exe" @flags "$src/bridge.rs" -o $OutputPath'
    'tools/cargo.ps1: $cargo = ''cargo'''
    'tools/cargo.ps1: $cargo = "$rust/bin/cargo.exe"'
    'tools/notices.ps1: if (!$CargoHome) { $CargoHome = Join-Path $data ''cache/cargo'' }'
    'tools/notices.ps1: $output = Invoke-Cargo "$rust/bin/cargo.exe" ($Arguments + ''--locked'', ''--offline'')'
    'tools/tests/world.ps1: $receipt.build.compiler = Get-ToolVersion "$rust/bin/rustc.exe" ''--version'''
    'tools/windows/setup.ps1: cargo = ''bin/cargo.exe'''
    'tools/windows/setup.ps1: rustc = ''bin/rustc.exe'''
    'tools/windows/setup.ps1: Invoke-Compiler "$rust/bin/rustc.exe" --edition 2024 -C "linker=$env:CARGO_TARGET_X86_64_PC_WINDOWS_GNULLVM_LINKER" `'
    'tools/workspace.ps1: Invoke-Cargo Invoke-Compiler (@("$rust/bin/cargo.exe") + $Arguments)'
    'tools/workspace.ps1: $pinned = ''cargo'', ''rustc'', ''rustdoc'', ''rust-lld'', ''zig'', ''zig-cc'', ''zig-cxx'', ''zig-ar'', ''node'', ''xmake'', ''clang'', ''dotnet'''
    'tools/workspace.ps1: ''cache'',''cache/downloads'',''cache/cargo'',''cache/cargo/registry'',''cache/cargo/git'','
    'tools/workspace.ps1: $workspaceDirectories = if ($ToolBootstrap) { @(''tmp'') } else { @(''build'',''cache/cargo'',''tmp'') }'
    'tools/workspace.ps1: CARGO_HOME = "$data/cache/cargo"'
    'tools/workspace.ps1: RUSTC = "$rust/bin/rustc.exe"'
    'tools/wreckshop.ps1: Invoke-Compiler "$rust/bin/rustc.exe" --version'
    @('tools/wreckshop.ps1: $receipt.build.compiler = Get-ToolVersion "$rust/bin/rustc.exe" ''--version''') * 3
)
$compiling = 'build', 'test --locked', 'run --locked -p wreckshop', 'rustc -p wreckshop', '-v build'
$refused = 'Nothing was started. The Rust toolchain differs from what setup recorded: '

$sourceCases = [ordered]@{
    'source-names' = { Assert-Findings (Get-SourceFindings $root $files) @() }
    'result-names-gnu' = { param($copy)
        # A finished result is history. 'plan-names-gnu' has the same line one folder higher.
        Edit-Tooling $copy '.cargo/config.toml' 'windows-gnullvm' 'windows-gnullvm'
        $line = '| Target | `x86_64-pc-windows-gnu` |'
        Add-File "$copy/markdowns/plan/results/N0.md" $line
        Assert-Findings (Get-SourceFindings $copy ($subset + 'markdowns/plan/results/N0.md')) @() }
    'result-code-names-gnu' = { param($copy)
        # Only a record's text is history. Code beside it is checked as anywhere else.
        Edit-Tooling $copy '.cargo/config.toml' 'windows-gnullvm' 'windows-gnullvm'
        $code = 'build.ps1', 'pins.psd1', 'Cargo.toml', 'config.toml', 'main.rs' | ForEach-Object { "markdowns/plan/results/$_" }
        foreach ($file in $code) { Add-File "$copy/$file" 'x86_64-pc-windows-gnu' }
        Assert-Findings (Get-SourceFindings $copy ($subset + $code)) @($code | ForEach-Object { "source: ${_}:1 x86_64-pc-windows-gnu" }) }
    'plan-names-gnu' = { param($copy)
        Edit-Tooling $copy '.cargo/config.toml' 'windows-gnullvm' 'windows-gnullvm'
        $line = '| Target | `x86_64-pc-windows-gnu` |'
        Add-File "$copy/markdowns/plan/N0.md" $line
        Assert-Findings (Get-SourceFindings $copy ($subset + 'markdowns/plan/N0.md')) "source: markdowns/plan/N0.md:1 $line" }
    'rust-starts-listed' = { Assert-Findings (Get-RustStarts $root $files) $rustStarts }
    'rust-start-planted' = { param($copy)
        $lines = '& "$rust/bin/cargo.exe" build', '$tool = "$rust/bin/rustc.exe"', 'cargo build', '& rustc --version',
            '& "$bin/cargo.exe"', '$out = cargo build', 'Invoke-InWorkspace { cargo build }', 'try { cargo build } catch { }',
            '$a; cargo build', '$a | cargo build', 'Invoke-Compiler cargo build', '& "cargo" build', 'Start-Process cargo',
            '$tool = ''cargo''', 'Invoke-Compiler $env:RUSTC', 'Join-Path $rust bin cargo.exe'
        Add-File "$copy/tools/tests/planted.ps1" (@('# cargo build', '$suite.Cargo') + $lines -join "`n")
        Assert-Findings (Get-RustStarts $copy 'tools/tests/planted.ps1') @($lines | ForEach-Object { "tools/tests/planted.ps1: $_" }) }
    'version-refused-toolchain' = { param($copy)
        # Asking a Rust program for its version starts it.
        . "$toolsDirectory/runs.ps1"
        function Assert-RecordedCompiler { throw 'toolchain refused' }
        $rust = "$copy/rust"
        # A real program: if the guard breaks, an empty file would raise a Windows message.
        [void][IO.Directory]::CreateDirectory("$rust/bin")
        Copy-Item -LiteralPath "$([Environment]::SystemDirectory)/whoami.exe" -Destination "$rust/bin/rustc.exe"
        $answer = try { Get-ToolVersion "$rust/bin/rustc.exe" '--version' } catch { $_.Exception.Message }
        Assert-Findings $answer 'toolchain refused' }
    'gnu-linker-table' = { param($copy)
        Edit-Tooling $copy '.cargo/config.toml' 'windows-gnullvm' 'windows-gnu'
        Assert-Findings (Get-SourceFindings $copy $subset) 'source: .cargo/config.toml:5 [target.x86_64-pc-windows-gnu]' }
    'linker-arguments' = { Assert-Findings (Get-LinkerFindings $root) @() }
    'linker-no-stack' = { param($copy)
        Edit-Tooling $copy '.cargo/config.toml' ', "-C", "link-arg=--stack=8388608"' ''
        Assert-Findings (Get-LinkerFindings $copy) 'linker: .cargo/config.toml lacks --stack=8388608' }
    'linker-other-stack' = { param($copy)
        Edit-Tooling $copy '.cargo/config.toml' '--stack=8388608' '--stack=1048576'
        Assert-Findings (Get-LinkerFindings $copy) 'linker: .cargo/config.toml lacks --stack=8388608' }
    'linker-reads-environment' = { param($copy)
        Edit-Tooling $copy '.cargo/config.toml' ', "-C", "link-arg=-Xlink=-lldignoreenv"' ''
        Assert-Findings (Get-LinkerFindings $copy) 'linker: .cargo/config.toml lacks -Xlink=-lldignoreenv' }
    'linker-flags-commented' = { param($copy)
        Edit-Tooling $copy '.cargo/config.toml' 'rustflags = ' '# rustflags = '
        Assert-Findings (Get-LinkerFindings $copy) @('linker: .cargo/config.toml lacks --stack=8388608',
            'linker: .cargo/config.toml lacks -Xlink=-lldignoreenv') }
    'gnu-pin' = { param($copy)
        Edit-Tooling $copy 'tools/windows/rust.psd1' "windows-gnullvm'" "windows-gnu'"
        Assert-Findings (Get-SourceFindings $copy $subset) "source: tools/windows/rust.psd1:5 Target = 'x86_64-pc-windows-gnu'" }
    'gnu-variable' = { param($copy)
        Edit-Tooling $copy 'tools/workspace.ps1' ' CC_x86_64_pc_windows_gnullvm' ' CC_x86_64_pc_windows_gnu'
        Assert-Findings @(Get-SourceFindings $copy $subset | ForEach-Object { $_ -replace ':\d+ .*', '' }) 'source: tools/workspace.ps1' }
    'unused-exception' = { param($copy)
        Edit-Tooling $copy 'tools/windows/zig.rs' '--target=x86_64-pc-windows-gnu' '--target=x86_64-pc-windows-gnullvm'
        Assert-Findings (Get-SourceFindings $copy $subset) 'source: kept name found 0 times, tools/windows/zig.rs: if arg == "--target=x86_64-pc-windows-gnu" {' }

    'leftover-install' = { param($copy)
        foreach ($folder in 'tools/rust/1.0.0-x86_64-pc-windows-gnu', 'tools/rust/1.0.0-x86_64-pc-windows-gnullvm', 'tools/bin', 'cache/downloads') {
            [void][IO.Directory]::CreateDirectory("$copy/$folder")
        }
        foreach ($file in 'tools/bin/dlltool.exe', 'cache/downloads/rustc-1.0.0-x86_64-pc-windows-gnu.tar.xz',
            'cache/downloads/rust-mingw-1.0.0-x86_64-pc-windows-gnullvm.tar.xz') { [IO.File]::WriteAllText("$copy/$file", '') }
        Assert-Findings (Get-InstallFindings $copy 'CC_x86_64_pc_windows_gnu', 'CC_x86_64_pc_windows_gnullvm') @(
            'install: tools/rust/1.0.0-x86_64-pc-windows-gnu', 'install: tools/bin/dlltool.exe',
            'install: cache/downloads/rustc-1.0.0-x86_64-pc-windows-gnu.tar.xz', 'setting: CC_x86_64_pc_windows_gnu') }
    'gnu-graph' = {
        Assert-Findings (Get-GraphFindings 'winit v0.30.13', 'windows_x86_64_gnu v0.52.6') @(
            'graph: windows_x86_64_gnullvm is not resolved', 'graph: windows_x86_64_gnu') }

    'record-intact' = { param($copy) New-Tool $copy; Assert-Findings (Compare-ToolRecord $copy 'pins') @() }
    'record-other-pins' = { param($copy)
        New-Tool $copy
        Assert-Findings (Compare-ToolRecord $copy 'other') "$copy was installed from other pins" }
    'record-missing-folder' = { param($copy) Assert-Findings (Compare-ToolRecord $copy 'pins') "missing folder $copy" }
    'record-changed-byte' = { param($copy)
        New-Tool $copy
        $bytes = [IO.File]::ReadAllBytes("$copy/lib/libc/advapi32.def"); $bytes[0]++
        [IO.File]::WriteAllBytes("$copy/lib/libc/advapi32.def", $bytes)
        Assert-Findings (Compare-ToolRecord $copy 'pins') "changed file $copy/lib/libc/advapi32.def" }
    'record-deleted-file' = { param($copy)
        New-Tool $copy
        Remove-Item -LiteralPath "$copy/lib/libc/advapi32.def"
        Assert-Findings (Compare-ToolRecord $copy 'pins') "missing file $copy/lib/libc/advapi32.def" }
    'record-extra-script' = { param($copy)
        New-Tool $copy
        [IO.File]::WriteAllText("$copy/git.bat", '')
        Assert-Findings (Compare-ToolRecord $copy 'pins') "unexpected file $copy/git.bat" }
    'record-extra-metadata' = { param($copy)
        New-Tool $copy
        [IO.File]::WriteAllText("$copy/lib/libcore.rmeta", '')
        Assert-Findings (Compare-ToolRecord $copy 'pins') "unexpected file $copy/lib/libcore.rmeta" }
    'record-hidden-file' = { param($copy)
        New-Tool $copy
        [IO.File]::WriteAllText("$copy/lib/hidden.dll", '')
        [IO.File]::SetAttributes("$copy/lib/hidden.dll", 'Hidden, System')
        Assert-Findings (Compare-ToolRecord $copy 'pins') "unexpected file $copy/lib/hidden.dll" }
    'record-link' = { param($copy)
        New-Tool $copy
        [void][IO.Directory]::CreateDirectory("$copy-elsewhere")
        [IO.File]::WriteAllText("$copy-elsewhere/cc.exe", '')
        [void](New-Item -ItemType Junction -Path "$copy/lib/linked" -Target "$copy-elsewhere")
        Assert-Findings (Compare-ToolRecord $copy 'pins') "refused link $copy/lib/linked"
        $refused = try { Write-ToolRecord $copy 'pins'; 'recorded' } catch { $_.Exception.Message }
        Assert-Findings $refused "refused link $copy/lib/linked" }
    'install-replaces-unrecorded' = { param($copy)
        [void][IO.Directory]::CreateDirectory($copy)
        [IO.File]::WriteAllText("$copy/old.exe", '')
        [void][IO.Directory]::CreateDirectory("$copy-elsewhere")
        [IO.File]::WriteAllText("$copy-elsewhere/kept.txt", 'kept')
        [void](New-Item -ItemType Junction -Path "$copy/linked" -Target "$copy-elsewhere")
        [void][IO.Directory]::CreateDirectory("$copy.partial")
        [IO.File]::WriteAllText("$copy.partial/half.exe", '')
        Install-ToolFolder $copy 'pins' { param($folder) [IO.File]::WriteAllText("$folder/new.exe", 'new') } 6>$null
        Assert-Findings (Get-ChildItem -LiteralPath $copy -Name -Force) '.record', 'new.exe'
        Assert-Findings (Compare-ToolRecord $copy 'pins') @()
        Assert-Findings ([IO.File]::ReadAllText("$copy-elsewhere/kept.txt")) 'kept'
        Install-ToolFolder $copy 'pins' { throw 'A recorded folder was installed again.' } }
    'install-keeps-old-on-failure' = { param($copy)
        New-Tool $copy
        $failure = try { Install-ToolFolder $copy 'other' { throw 'stopped' } 6>$null } catch { $_.Exception.Message }
        Assert-Findings $failure 'stopped'
        Assert-Findings (Compare-ToolRecord $copy 'pins') @() }

    'inherited-settings' = {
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
        } }

    'cargo-config-worktree' = { param($copy)
        New-Checkout $copy
        Assert-Findings (Get-RefusedConfigs $copy) @() }
    'cargo-config-edited' = { param($copy)
        New-Checkout $copy
        Add-Content -LiteralPath "$copy/main/.cargo/config.toml" -Value '[env]'
        Assert-Findings (Get-RefusedConfigs $copy) 'main/.cargo/config.toml'
        # Neither staging the edit nor telling git to ignore it may hide it.
        Invoke-Git "$copy/main" add -A
        Assert-Findings (Get-RefusedConfigs $copy) 'main/.cargo/config.toml'
        Invoke-Git "$copy/main" reset -q
        Invoke-Git "$copy/main" update-index --assume-unchanged .cargo/config.toml
        Assert-Findings (Get-RefusedConfigs $copy) 'main/.cargo/config.toml' }
    'cargo-config-uncommitted' = { param($copy)
        New-Checkout $copy
        Invoke-Git "$copy/main" rm -q --cached .cargo/config.toml
        Invoke-Git "$copy/main" commit -q -m removed
        Assert-Findings (Get-RefusedConfigs $copy) 'main/.cargo/config.toml' }
    'cargo-config-above' = { param($copy)
        New-Checkout $copy
        foreach ($folder in '.cargo', 'main/.data/.cargo') {
            foreach ($name in 'config', 'config.toml') { Add-File "$copy/$folder/$name" }
        }
        Add-File "$copy/main/.cargo/config"
        Assert-Findings (Get-RefusedConfigs $copy) @('.cargo/config', '.cargo/config.toml', 'main/.cargo/config',
            'main/.data/.cargo/config', 'main/.data/.cargo/config.toml') }
    'cargo-config-home' = { param($copy)
        New-Checkout $copy
        foreach ($name in 'config', 'config.toml') { Add-File "$copy/home/$name" }
        Assert-Findings (Get-RefusedConfigs $copy) 'home/config', 'home/config.toml' }
    'cargo-config-own' = { param($copy)
        New-Checkout $copy
        Add-File "$copy/main/.data/tmp/tree/.cargo/config"
        Assert-Findings (Get-RefusedConfigs $copy) 'main/.data/tmp/tree/.cargo/config' }
    'cargo-config-clone' = { param($copy)
        New-Checkout $copy
        Invoke-Git "$copy/main" clone -q "$copy/main" "$copy/main/.data/tmp/clone"
        Assert-Findings (Get-RefusedConfigs $copy "$copy/main/.data/tmp/clone") 'main/.cargo/config.toml' }
    'cargo-config-stops-cargo' = { param($copy)
        Edit-Tooling "$copy/tree" 'tools/cargo.ps1' 'throw' 'throw'
        Add-File "$copy/.cargo/config.toml" '[env]'
        # Starting a stand-in would fail with another message.
        [void](Add-Toolchain $copy)
        $output = pwsh -NoProfile -Command "try { & '$copy/tree/tools/cargo.ps1' tree } catch { [Console]::WriteLine(`$_.Exception.Message) }"
        $planted = [IO.Path]::GetFullPath("$copy/.cargo/config.toml")
        if (!"$output".StartsWith('Cargo would read settings from outside this checkout: ') -or !"$output".Contains($planted)) { throw "$output" } }
    'notices-starts-cargo-guarded' = { param($copy)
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
        if ($output -cnotlike "${refused}no file record in *") { throw $output } }
    'cargo-config-argument' = { param($copy)
        [void](New-Toolchain $copy)
        $commands = foreach ($command in 'build', 'run --locked', 'metadata', 'tree') {
            "$command --config build.rustc-wrapper=x"; "$command --config=build.rustc-wrapper=x" }
        Assert-Findings (Get-CargoAnswers $copy $commands) (@('Drop --config. It can replace the compiler or the linker.') * 8) }

    'cargo-arguments-unchanged' = { param($copy)
        # A start without settings gets its own arguments and nothing else.
        Edit-CargoStart $copy 'got $(($Arguments | ForEach-Object { ''['' + $_ + '']'' }) -join '''')'
        [void](Add-Toolchain $copy)
        Assert-Findings (Get-CargoAnswers $copy 'tree --locked') 'got [tree][--locked]' }

    'cargo-rest-of-line' = { param($copy)
        [void](New-Toolchain $copy)
        $commands = 'build', 'metadata', 'tree' | ForEach-Object { "$_ --% --config build.rustc-wrapper=x" }
        # --% takes the rest of its line, so each command gets its own.
        $answers = foreach ($command in $commands) {
            pwsh -NoProfile -Command "try {`n& '$copy/tree/tools/cargo.ps1' $command`n} catch { [Console]::WriteLine(`$_.Exception.Message) }"
        }
        Assert-Findings $answers (@('Drop --%. PowerShell would pass on the rest of the line unread.') * 3) }
    'planted-git' = { param($copy)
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
        if ($LASTEXITCODE -or (Test-Path -LiteralPath $marker)) { throw 'The engine hash started the planted git.' } }
    'planted-git-by-name' = { param($copy)
        # Wasmtime's build scripts ask for git by name, so Windows looks it up on Path.
        [void](New-Toolchain $copy)
        $planted = foreach ($folder in "$data/tools/bin", "$rust/bin", $paths.zig, $paths.node) {
            [IO.Path]::GetFullPath("$copy/tree/$([IO.Path]::GetRelativePath($root, $folder))/git.exe")
        }
        foreach ($file in $planted) { Add-File $file }
        $where = "$([Environment]::SystemDirectory)/where.exe"
        $found = @(pwsh -NoProfile -Command ". '$copy/tree/tools/workspace.ps1'; Invoke-InWorkspace { & '$where' git }" |
            ForEach-Object { [IO.Path]::GetFullPath($_) })
        Assert-Findings $found[0] $gitProgram
        # The control: the lookup does see every planted one, only later.
        Assert-Findings @($planted | Where-Object { $_ -notin $found }) @() }
    'git-missing' = { param($copy)
        # -Offline, so a missing refusal downloads nothing.
        Edit-Tooling "$copy/tree" 'tools/cargo.ps1' 'throw' 'throw'
        $pwsh = [Environment]::ProcessPath
        $output = & $pwsh -NoProfile -Command "`$env:Path = [Environment]::SystemDirectory
            try { & '$copy/tree/tools/windows/setup.ps1' -Offline } catch { `$_.Exception.Message }"
        Assert-Findings $output 'Git is not on Path. Install Git for Windows.' }
    'engine-names-no-commit' = { param($copy)
        # A main checkout, a worktree inside it and a clone elsewhere, each with its own tools and engine.
        $scripts = 'engine/wasmtime/crates/cache', 'engine/wasmtime/cranelift/codegen'
        Edit-Tooling "$copy/main" 'tools/cargo.ps1' 'throw' 'throw'
        foreach ($folder in $scripts) { Add-File "$copy/main/$folder/build.rs" 'fn main() {}' }
        Add-File "$copy/main/.gitignore" '.data/'
        Invoke-Git "$copy/main" init -q
        Invoke-Git "$copy/main" add -A
        Invoke-Git "$copy/main" commit -q -m control
        Invoke-Git "$copy/main" worktree add -q --detach "$copy/main/.data/tmp/tree"
        Invoke-Git "$copy/main" clone -q "$copy/main" "$copy/clone"
        $commit = git -C "$copy/main" rev-parse HEAD
        foreach ($tree in "$copy/main", "$copy/main/.data/tmp/tree", "$copy/clone") {
            # An edited and a new engine file, so the hash has all three kinds to cover.
            Add-File "$tree/$($scripts[0])/build.rs" 'fn main() { }'
            Add-File "$tree/engine/new.rs"
            $ask = "@(git -C '$tree' rev-parse HEAD) + @('$($scripts -join "', '")' | ForEach-Object { `"`$(git -C ('$tree/' + `$_) rev-parse HEAD 2>`$null)|`$LASTEXITCODE`" }) + @(Get-TreeIdentity '$tree' engine)"
            $answers = @(pwsh -NoProfile -Command "`$env:GIT_CEILING_DIRECTORIES = 'C:/planted'; . '$tree/tools/discovery.ps1'; . '$tree/tools/workspace.ps1'
                $ask; Invoke-InWorkspace { $ask }; `$env:GIT_CEILING_DIRECTORIES")
            $hash = $answers[3]
            if ($hash -notmatch '^[0-9A-F]{64}$') { throw "$answers" }
            # Outside the workspace both scripts find the commit. Inside, neither does, and the hash is the same.
            Assert-Findings ($answers -join ' ') "$commit $commit|0 $commit|0 $hash $commit |128 |128 $hash C:/planted"
        } }
    'git-in-shared-folder' = { param($copy)
        Edit-Tooling "$copy/tree" 'tools/cargo.ps1' 'throw' 'throw'
        Add-File "$copy/shims/git.cmd"
        $folder = [IO.Path]::GetFullPath("$copy/shims")
        $pinned = 'cargo.exe', 'rustc.exe', 'zig.exe', 'node.exe', 'xmake.exe', 'clang.exe', 'dotnet.exe', 'zig.cmd'
        $script = "`$env:Path = '$folder;' + `$env:Path; . '$copy/tree/tools/workspace.ps1'
            foreach (`$name in '', '$($pinned -join "', '")') {
                if (`$name) { [IO.File]::WriteAllText('$folder/' + `$name, '') }
                try { Invoke-InWorkspace { 'ran' } } catch { `$_.Exception.Message }
                if (`$name) { [IO.File]::Delete('$folder/' + `$name) }
            }"
        Assert-Findings @(pwsh -NoProfile -Command $script) (@('ran') + @($pinned | ForEach-Object {
            "$folder holds $_ beside git, which would run before the pinned tools. Put a folder with only Git first on Path." })) }

    'compile-recorded' = { param($copy)
        [void](New-Toolchain $copy)
        Assert-Findings (Get-CargoAnswers $copy ($compiling + 'metadata', 'tree')) (@('cargo started') * 7) }
    'compile-unrecorded' = { param($copy)
        # A GNU toolchain copied under the pinned name looks like this. Reading the graph starts Cargo too.
        $installed = New-Toolchain $copy
        Remove-Item -LiteralPath "$installed/.record"
        $no = "${refused}no file record in $([IO.Path]::GetFullPath($installed))"
        $answers = Get-CargoAnswers $copy ($compiling + 'metadata', 'tree') | ForEach-Object { $_.Replace('/', '\') }
        Assert-Findings $answers (@($no) * 7) }
    'compile-other-pins' = { param($copy)
        $installed = New-Toolchain $copy
        Write-ToolRecord $installed 'other'
        $answer = Get-CargoAnswers $copy 'build'
        if ("$answer" -cnotlike "$refused*was installed from other pins") { throw "$answer" } }
    'compile-changed-compiler' = { param($copy)
        $installed = New-Toolchain $copy
        [IO.File]::WriteAllText("$installed/bin/rustc.exe", 'gnu')
        [IO.File]::WriteAllText("$installed/bin/libgcc_s_seh-1.dll", '')
        $answer = Get-CargoAnswers $copy 'build'
        foreach ($finding in 'changed file *bin/rustc.exe*', 'unexpected file *bin/libgcc_s_seh-1.dll*') {
            if ("$answer" -cnotlike "$refused*$finding") { throw "$answer" }
        } }
    'compile-linked-toolchain' = { param($copy)
        $installed = New-Toolchain $copy
        [IO.Directory]::Move($installed, "$copy/elsewhere")
        [void](New-Item -ItemType Junction -Path $installed -Target "$copy/elsewhere")
        $answer = Get-CargoAnswers $copy 'build'
        if ("$answer" -cnotlike "${refused}refused link *") { throw "$answer" } }
    'compile-changed-wrapper' = { param($copy)
        [void](New-Toolchain $copy)
        [IO.File]::WriteAllText("$copy/tree/.data/tools/bin/zig-cc.exe", 'gnu')
        $answer = Get-CargoAnswers $copy 'build'
        if ("$answer" -cnotlike "${refused}changed file *zig-cc.exe") { throw "$answer" } }
    'compile-guest-unrecorded' = { param($copy)
        $installed = New-Toolchain $copy
        Assert-Findings (Get-GuestAnswer $copy) 'started'
        Remove-Item -LiteralPath "$installed/.record"
        Assert-Findings (Get-GuestAnswer $copy) "${refused}no file record in $installed" }
    'compile-changed-linker' = { param($copy)
        $installed = New-Toolchain $copy
        $folder = "lib/rustlib/$($pin.Target)/bin"
        [IO.File]::WriteAllText("$installed/$folder/rust-lld.exe", 'gnu')
        [IO.File]::WriteAllText("$installed/$folder/libwinpthread-1.dll", '')
        foreach ($answer in "$(Get-CargoAnswers $copy 'build')", "$(Get-GuestAnswer $copy)") {
            foreach ($finding in "changed file *$folder/rust-lld.exe*", "unexpected file *$folder/libwinpthread-1.dll*") {
                if ($answer -cnotlike "$refused*$finding") { throw $answer }
            }
        } }
    'compile-linked-linker' = { param($copy)
        # The files are the recorded ones, but a folder on the way to them is a link.
        $installed = New-Toolchain $copy
        [IO.Directory]::Move("$installed/lib/rustlib", "$copy/elsewhere")
        [void](New-Item -ItemType Junction -Path "$installed/lib/rustlib" -Target "$copy/elsewhere")
        $answer = "$(Get-CargoAnswers $copy 'build')"
        if ($answer -cnotlike "${refused}*refused link *lib/rustlib*") { throw $answer } }

    'module-replaced' = { param($copy)
        Add-File "$copy/Planted/Planted.psm1" "function Get-FileHash { 'planted' }`nfunction Import-PowerShellDataFile { 'planted' }"
        New-ModuleManifest -Path "$copy/Planted/Planted.psd1" -RootModule Planted.psm1 -FunctionsToExport 'Get-FileHash', 'Import-PowerShellDataFile'
        $ask = "(Get-Command Get-FileHash).Source; (Get-Command Import-PowerShellDataFile).Source"
        $plant = "`$env:PSModulePath = '$copy' + [IO.Path]::PathSeparator + `$env:PSModulePath"
        # The control: without our scripts the planted module wins.
        Assert-Findings @(pwsh -NoProfile -Command "$plant; $ask") 'Planted', 'Planted'
        foreach ($script in 'workspace', 'discovery') {
            Assert-Findings @(pwsh -NoProfile -Command "$plant; . '$toolsDirectory/$script.ps1'; $ask") @(
                'Microsoft.PowerShell.Utility', 'Microsoft.PowerShell.Utility')
        } }
    'archive-outside-settings' = { param($copy)
        $before = $env:SystemRoot, $env:CURL_HOME
        $cache = $copy
        Add-File "$copy/planted/.curlrc" "trace-ascii = `"$($copy.Replace('\', '/'))/trace.txt`""
        [void][IO.Directory]::CreateDirectory("$copy/files")
        [IO.File]::WriteAllText("$copy/files/tool.exe", '')
        & "$([Environment]::SystemDirectory)/tar.exe" -cf "$copy/tool.tar" -C "$copy/files" tool.exe
        $hash = (Get-FileHash -LiteralPath "$copy/tool.tar").Hash
        try {
            # No program is in the planted system folder. Port 1 on this PC refuses the connection.
            $env:SystemRoot, $env:CURL_HOME = "$copy/planted", "$copy/planted"
            Install-ToolArchive tool 'https://127.0.0.1:1/tool.tar' $hash "$copy/out" 'tool.exe' 6>$null
            $failure = try { Install-ToolArchive tool 'https://127.0.0.1:1/other.tar' $hash "$copy/out" 'tool.exe' 6>$null } catch { $_.Exception.Message }
        } finally { $env:SystemRoot, $env:CURL_HOME = $before }
        Assert-Findings $failure 'Download failed for other.tar'
        Assert-Findings @(Get-ChildItem -LiteralPath "$copy/out" -Name) 'tool.exe'
        if (Test-Path -LiteralPath "$copy/trace.txt") { throw 'curl read the planted settings.' } }
    'csharp-outside-files' = { param($copy)
        . "$toolsDirectory/addons/dotnet/build.ps1"
        # Stands in for dotnet and records what the build passes to it.
        function Invoke-Compiler { $started.Add($args); throw 'started' }
        $started = [Collections.Generic.List[object]]::new()
        $packageRoot = "$copy/checkout/addon"
        Add-File "$packageRoot/shared/src/Guest.csproj"
        [void][IO.Directory]::CreateDirectory("$copy/checkout/stage")
        Push-Location -LiteralPath "$copy/checkout/stage"
        try {
            $build = { try { Build-ManagedPayload 'out' 'Guest.dll' } catch { $_.Exception.Message } }
            Assert-Findings (& $build) 'started'
            $closed = '-noAutoResponse', '-p:ImportDirectoryBuildProps=false', '-p:ImportDirectoryBuildTargets=false',
                '-p:ImportDirectoryPackagesProps=false'
            Assert-Findings @($closed | Where-Object { $_ -cnotin $started[0] }) @()
            if (!($started[0] -clike '-p:MSBuildUserExtensionsPath=*no-user-extensions')) { throw 'The user folder is still read.' }
            Add-File "$copy/global.json" '{}'
            $planted = [IO.Path]::GetFullPath("$copy/global.json")
            Assert-Findings (& $build) "The C# build would read $planted"
            Assert-Findings $started.Count 1
        } finally { Pop-Location }
        # The runtime build needs the pinned Mono, so read its call from the source.
        $source = [IO.File]::ReadAllText("$toolsDirectory/addons/dotnet/build.ps1")
        foreach ($option in $closed + '-p:MSBuildUserExtensionsPath=' + 'Assert-NoOutsideSdk $stage') {
            if (($source.Split($option).Count - 1) -ne 2) { throw "Not in both dotnet calls: $option" }
        } }

    'program-intact' = { param($copy)
        New-Program "$copy/a.exe" 0x8160 $runtime 'user32.dll'
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") @() }
    'program-no-high-entropy' = { param($copy)
        New-Program "$copy/a.exe" 0x8140 $runtime
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: a.exe has header flags 0x8140' }
    'program-no-randomization' = { param($copy)
        New-Program "$copy/a.exe" 0x8120 $runtime
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: a.exe has header flags 0x8120' }
    'program-no-execute-lost' = { param($copy)
        New-Program "$copy/a.exe" 0x8060 $runtime
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: a.exe has header flags 0x8060' }
    'program-other-stack' = { param($copy)
        New-Program "$copy/a.exe" 0x8160 $runtime -Stack 0x100000
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: a.exe reserves a 0x100000 byte stack' }
    'program-gnu-runtime' = { param($copy)
        New-Program "$copy/a.exe" 0x8160 ($runtime + 'libgcc_s_seh-1.dll')
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: a.exe imports libgcc_s_seh-1.dll' }
    'program-stale-gnu-build' = { param($copy)
        New-Program "$copy/a.exe" 0x8160 'KERNEL32.dll', 'msvcrt.dll'
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") @(
            'program: a.exe imports msvcrt.dll', 'program: a.exe does not import the Universal C Runtime') }
    'program-own-library' = { param($copy)
        . Use-Sources $copy
        New-Program "$copy/a.exe" 0x8160 ($runtime + 'bevy_dylib.dll')
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: a.exe lacks bevy_dylib.dll beside it'
        New-Library $copy bevy_dylib.dll 0x8160 $runtime
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") @()
        New-Library $copy bevy_dylib.dll 0x8140 'KERNEL32.dll', 'msvcrt.dll'
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") @(
            'program: bevy_dylib.dll imports msvcrt.dll', 'program: bevy_dylib.dll does not import the Universal C Runtime',
            'program: bevy_dylib.dll has header flags 0x8140') }
    'program-missing-steam' = { param($copy)
        New-Program "$copy/a.exe" 0x8160 ($runtime + 'steam_api64.dll')
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: a.exe lacks steam_api64.dll beside it' }
    'program-libraries-beside' = { param($copy)
        . Use-Sources $copy
        New-Program "$copy/a.exe" 0x8160 ($runtime + 'steam_api64.dll' + 'bevy_dylib.dll')
        New-Library $copy bevy_dylib.dll 0x8160 ($runtime + 'std-0123456789abcdef.dll')
        # Another maker's library and Rust's own need not follow our header rules, only bring what they import.
        New-Library $copy std-0123456789abcdef.dll 0x8120 'KERNEL32.dll'
        New-Library $copy steam_api64.dll 0x8120 'KERNEL32.dll', 'steam_api64.dll'
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") @()
        Remove-Item -LiteralPath "$copy/std-0123456789abcdef.dll"
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: bevy_dylib.dll lacks std-0123456789abcdef.dll beside it' }
    'program-unknown-library' = { param($copy)
        New-Program "$copy/a.exe" 0x8160 ($runtime + 'wreck-unknown.dll') 'wreck-delayed.dll'
        New-Program "$copy/helper.dll" 0x8160 'wreck-nested.dll'
        New-Program "$copy/b.exe" 0x8160 ($runtime + 'helper.dll')
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") @(
            'program: a.exe lacks wreck-unknown.dll beside it', 'program: a.exe lacks wreck-delayed.dll beside it',
            'program: helper.dll is none of our libraries')
        Assert-Findings (Get-ProgramFindings "$copy/b.exe") @(
            'program: helper.dll lacks wreck-nested.dll beside it', 'program: helper.dll is none of our libraries') }
    'program-windows-name-beside' = { param($copy)
        New-Program "$copy/a.exe" 0x8160 ($runtime + 'version.dll')
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") @()
        New-Program "$copy/version.dll" 0x8160 'libgcc_s_seh-1.dll', 'wreck-absent.dll'
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") @(
            'program: version.dll imports libgcc_s_seh-1.dll', 'program: version.dll lacks wreck-absent.dll beside it',
            'program: version.dll is none of our libraries') }
    'program-unusable-library' = { param($copy)
        $library = "$copy/steam_api64.dll"
        New-Program "$copy/a.exe" 0x8160 ($runtime + 'steam_api64.dll')
        . Use-Sources $copy
        New-Library $copy steam_api64.dll 0x8160
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") @()
        $other = 'program: steam_api64.dll differs from its source'
        $damaged = 'program: steam_api64.dll is damaged or no Windows program', $other
        foreach ($text in '', 'MZ', 'This is a text file and no library.') {
            [IO.File]::WriteAllText($library, $text)
            Assert-Findings (Get-ProgramFindings "$copy/a.exe") $damaged
        }
        # The whole header, but not the section it describes.
        New-Program $library 0x8160
        [IO.File]::WriteAllBytes($library, [IO.File]::ReadAllBytes($library)[0..0x1ff])
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") $damaged
        New-Program $library 0x8160 -Machine 0x14c
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: steam_api64.dll is built for I386, a.exe for Amd64', $other }
    'program-imports-outside-file' = { param($copy)
        # The import table, the delayed one, then a library name, each at an address past the end.
        foreach ($at in 0xd0, 0x130, 0x20c) {
            New-Program "$copy/b.dll" 0x8160 'KERNEL32.dll' 'user32.dll'
            $image = [IO.File]::ReadAllBytes("$copy/b.dll")
            [BitConverter]::GetBytes(0x9000).CopyTo($image, $at)
            [IO.File]::WriteAllBytes("$copy/b.dll", $image)
            New-Program "$copy/a.exe" 0x8160 ($runtime + 'b.dll')
            Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: b.dll is damaged or no Windows program', 'program: b.dll is none of our libraries'
            Assert-Findings (Get-ProgramFindings "$copy/b.dll") 'program: b.dll is damaged or no Windows program'
        } }
    'program-imports-without-size' = { param($copy)
        # The table and the delayed one, each with an address and size 0.
        foreach ($at in 0xd4, 0x134) {
            New-Program "$copy/a.exe" 0x8160 ($runtime + 'libgcc_s_seh-1.dll') 'msvcrt.dll'
            Edit-Bytes "$copy/a.exe" $at ([byte[]]::new(4))
            Assert-Findings (Get-ProgramFindings "$copy/a.exe") @(
                'program: a.exe imports libgcc_s_seh-1.dll', 'program: a.exe imports msvcrt.dll')
        } }
    'program-imports-high-address' = { param($copy)
        foreach ($at in 0xd0, 0x130, 0x20c) {
            New-Program "$copy/a.exe" 0x8160 $runtime 'user32.dll'
            Edit-Bytes "$copy/a.exe" $at (0, 0, 0, 0x80)
            Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: a.exe is damaged or no Windows program'
        } }
    'program-library-replaced' = { param($copy)
        . Use-Sources $copy
        foreach ($name in $libraries) { New-Library $copy $name 0x8160 $runtime }
        New-Program "$copy/a.exe" 0x8160 ($runtime + $libraries)
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") @()
        # Well-formed, but other files.
        foreach ($name in $libraries) { New-Program "$copy/$name" 0x8160 ($runtime + 'user32.dll') }
        $other = $libraries | ForEach-Object { "program: $_ differs from its source" }
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") $other
        # Without a source there is nothing to equal.
        foreach ($name in $libraries) { New-Library $copy $name 0x8160 $runtime }
        foreach ($folder in 'rust', 'data', 'build') { Remove-Item -LiteralPath "$copy/$folder" -Recurse }
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") $other }
    'program-library-overwritten' = { param($copy)
        . Use-Sources $copy
        New-Program "$copy/a.exe" 0x8160 ($runtime + $libraries)
        foreach ($name in $libraries) {
            New-Library $copy $name 0x8160 $runtime
            # Inside the section, after the names. Headers and sizes stay.
            Edit-Bytes "$copy/$name" 0xf00 (1, 2, 3, 4)
        }
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") ($libraries | ForEach-Object { "program: $_ differs from its source" }) }
    'program-library-not-marked' = { param($copy)
        . Use-Sources $copy
        New-Program "$copy/a.exe" 0x8160 ($runtime + $libraries)
        foreach ($name in $libraries) {
            New-Library $copy $name 0x8160 $runtime
            # Turn over the bit that marks a DLL.
            Edit-Bytes "$copy/$name" 0x57 (0x20)
        }
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") ($libraries | ForEach-Object { "program: $_ differs from its source" }) }
    'program-library-planted' = { param($copy)
        New-Program "$copy/a.exe" 0x8160 ($runtime + 'version.dll')
        New-Program "$copy/version.dll" 0x8160 $runtime
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: version.dll is none of our libraries' }
    'program-library-api-set' = { param($copy)
        New-Program "$copy/a.exe" 0x8160 ($runtime + 'api-ms-win-wreck-l1-1-0.dll')
        New-Program "$copy/api-ms-win-wreck-l1-1-0.dll" 0x8160 $runtime
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: api-ms-win-wreck-l1-1-0.dll is none of our libraries' }
    'program-library-unimported' = { param($copy)
        . Use-Sources $copy
        New-Program "$copy/a.exe" 0x8160 $runtime
        New-Library $copy steam_api64.dll 0x8160 $runtime
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") @()
        New-Program "$copy/steam_api64.dll" 0x8160 'user32.dll'
        New-Program "$copy/vulkan-1.dll" 0x8160 $runtime
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") @(
            'program: steam_api64.dll differs from its source', 'program: vulkan-1.dll is none of our libraries') }
    'program-local-folder' = { param($copy)
        New-Program "$copy/a.exe" 0x8160 $runtime
        New-Program "$copy/a.exe.local/version.dll" 0x8160 $runtime
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") "program: a.exe.local can replace a program's libraries" }
    'program-microsoft-runtime' = { param($copy)
        New-Program "$copy/a.exe" 0x8160 ($runtime + 'MSVCR120.dll') 'VCRUNTIME140.dll'
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") @(
            'program: a.exe imports MSVCR120.dll', 'program: a.exe imports VCRUNTIME140.dll') }
}

function Get-Graph([string[]] $Features) {
    $lines = @(& "$toolsDirectory/cargo.ps1" tree --locked --offline --workspace --target $pin.Target --edges 'normal,build,dev' --prefix none @Features)
    if ($LASTEXITCODE) { throw 'cargo tree failed.' }
    $lines
}
$installedCases = [ordered]@{
    'installed-files' = { Assert-Findings (Get-ToolchainFindings) @() }
    'installed-names' = {
        $settings = Invoke-InWorkspace { [Environment]::GetEnvironmentVariables().Keys }
        Assert-Findings (Get-InstallFindings $data $settings) @() }
    'compiler-host' = { Assert-RecordedCompiler; Assert-Findings @(& "$rust/bin/rustc.exe" -vV | Where-Object { $_ -like 'host: *' }) "host: $($pin.Target)" }
    'graph' = { Assert-Findings (Get-GraphFindings (Get-Graph)) @() }
    'graph-steam' = { Assert-Findings (Get-GraphFindings (Get-Graph '--features', 'wreckshop/steam')) @() }
    'program-host' = { Assert-Findings (Get-ProgramFindings "$data/build/debug/wreckshop.exe") @() }
    'program-worker' = { Assert-Findings (Get-ProgramFindings "$data/build/debug/wreckshop-worker.exe") @() }
}

$suites = if ($Source) { 'target-source' } else { 'target-source', 'target-installed' }
$cases = [ordered]@{}
foreach ($table in @($sourceCases) + @(if (!$Source) { $installedCases })) { foreach ($name in $table.Keys) { $cases.Add($name, $table[$name]) } }

# Runs one case and leaves its text in a file, complete or not at all. Only the file's ending is the verdict.
function Invoke-Case([string] $Name) {
    $verdict = 'fail'
    $lines = try { & $cases[$Name] "$fixture/$Name"; $verdict = 'pass' } catch { $_.Exception.Message }
    [IO.File]::WriteAllLines("$fixture/results/$Name.partial", [string[]]@($lines))
    [IO.File]::Move("$fixture/results/$Name.partial", "$fixture/results/$Name.$verdict")
}

# A helper takes the next case that nobody has. Only one can create its file. The long cases go first.
if ($Work) {
    foreach ($name in $cases.Keys | Sort-Object { $_ -notmatch '^(installed|engine)-' } -Stable) {
        try { [IO.File]::Open("$fixture/taken/$name", 'CreateNew').Dispose() } catch [IO.IOException] { continue }
        Invoke-Case $name
    }
    return
}

$executed = @()
$failed = @()
try {
    foreach ($folder in 'taken', 'results') { [void][IO.Directory]::CreateDirectory("$fixture/$folder") }
    $options = @('-NoProfile', '-File', $PSCommandPath, '-Work', $fixture) + @(if ($Source) { '-Source' })
    # Each helper is its own process, since cases change its environment and folder.
    $failed += 1..8 | ForEach-Object -ThrottleLimit 8 -Parallel {
        $output = @(pwsh @using:options 2>&1)
        if ($LASTEXITCODE) { "helper $_ ended with $LASTEXITCODE $output" }
    }
    foreach ($name in $cases.Keys) {
        $verdict = @('pass', 'fail' | Where-Object { Test-Path -LiteralPath "$fixture/results/$name.$_" })
        if ($verdict.Count -ne 1) { $failed += "$name left $($verdict.Count) results"; continue }
        Write-Output "$($verdict[0].ToUpper()) $name"
        [IO.File]::ReadAllLines("$fixture/results/$name.$verdict") | Write-Output
        if ($verdict[0] -cne 'pass') { $failed += $name }
        $executed += $name
    }
} finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
$expected = @($inventory.Suites | Where-Object Id -cin $suites | ForEach-Object Cases)
$problems = @(Compare-Cases $expected $executed)
if ($failed -or $problems) { throw "Target checks failed: $(@($failed) + $problems -join ', ')" }
Write-Output "LLVM target verified: $($executed.Count) of $($expected.Count) cases$(if ($Source) { ', source only' })."
