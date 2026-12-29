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
    $package = @($inventory.Packages | Where-Object Id -ceq $targetExamples.Movement)
    $target = @((Import-PowerShellDataFile "$toolsDirectory/addons/catalog.psd1").Targets | Where-Object Id -ceq 'rust')
    . "$toolsDirectory/addons/build.ps1"
    # The fixture executables are text. Preserve the direct compiler check before the start marker.
    function Get-ToolVersion([string] $Tool, [string[]] $Arguments) { 'fixture 1.0' }
    function Invoke-Compiler { throw 'started' }
    $result = Build-Addons -Packages $package -Targets $target -Inventory $inventory 6> $null
    $receipt = Get-Content -LiteralPath "$($matrixPaths.validation)/$($result.receipt)" -Raw | ConvertFrom-Json
    if ($receipt.stage -cne 'build') { "stopped at $($receipt.stage)" }
    $receipt.error
}

$compiling = 'build', 'test --locked', 'run --locked -p wreckshop', 'rustc -p wreckshop', '-v build'
$refused = 'Nothing was started. The Rust toolchain differs from what setup recorded: '

function Get-Graph([string[]] $Features) {
    $lines = @(& "$toolsDirectory/cargo.ps1" tree --locked --offline --workspace --target $pin.Target --edges 'normal,build,dev' --prefix none @Features)
    if ($LASTEXITCODE) { throw 'cargo tree failed.' }
    $lines
}
