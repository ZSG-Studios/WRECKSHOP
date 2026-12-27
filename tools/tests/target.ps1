#Requires -Version 7.2
# Prove that Windows uses only the pinned LLVM tools. -Source skips what needs a finished build.
param([switch] $Source)
$ErrorActionPreference = 'Stop'
$toolsDirectory = Split-Path -Parent $PSScriptRoot
. "$toolsDirectory/discovery.ps1"
. "$toolsDirectory/workspace.ps1"
. "$toolsDirectory/windows/toolchain.ps1"
. "$toolsDirectory/windows/target.ps1"
$inventory = Get-Inventory

$files = @(git -C $root ls-files --cached --others --exclude-standard)
if ($LASTEXITCODE -or !$files) { throw 'Cannot list the source files.' }
$subset = @($files | Where-Object { $_ -like 'tools/*' -or $_ -like '.cargo/*' })
$fixtureParent = [IO.Directory]::CreateDirectory("$data/tmp").FullName
$fixture = Join-Path $fixtureParent "target-$([guid]::NewGuid().ToString('N'))"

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
function New-Program([string] $Path, [int] $Flags, [string[]] $Imports, [string[]] $Delayed, [long] $Stack = 0x100000) {
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $Path))
    $image = [byte[]]::new(0x1000)
    $put = { param($at, $value) [BitConverter]::GetBytes($value).CopyTo($image, $at) }
    & $put 0 ([uint16]0x5a4d); & $put 0x3c 0x40; & $put 0x40 0x4550
    & $put 0x44 ([uint16]0x8664); & $put 0x46 ([uint16]1); & $put 0x54 ([uint16]240); & $put 0x56 ([uint16]0x22)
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
$passedOn = 'SystemRoot', 'ComSpec', 'PATHEXT', 'USERPROFILE', 'LOCALAPPDATA', 'ProgramFiles(x86)',
    'HTTPS_PROXY', 'CARGO_BUILD_JOBS', 'RUST_BACKTRACE', 'RUST_LOG'
$linker = 'CARGO_TARGET_X86_64_PC_WINDOWS_GNULLVM_LINKER'

$sourceCases = [ordered]@{
    'source-names' = { Assert-Findings (Get-SourceFindings $root $files) @() }
    'gnu-linker-table' = { param($copy)
        Edit-Tooling $copy '.cargo/config.toml' 'windows-gnullvm' 'windows-gnu'
        Assert-Findings (Get-SourceFindings $copy $subset) 'source: .cargo/config.toml:5 [target.x86_64-pc-windows-gnu]' }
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
            foreach ($name in $inherited + $linker + $passedOn) {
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
            Assert-Findings $inside[$linker] "$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe"
            Assert-Findings @($inherited + $linker + $passedOn | Where-Object {
                    [Environment]::GetEnvironmentVariable($_) -cne 'absent-tool.exe' }) @()
        } finally {
            foreach ($name in $before.Keys) { [Environment]::SetEnvironmentVariable($name, ($before[$name] ?? [NullString]::Value)) }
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
        New-Program "$copy/a.exe" 0x8160 $runtime -Stack 0x10000
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: a.exe reserves a 0x10000 byte stack' }
    'program-gnu-runtime' = { param($copy)
        New-Program "$copy/a.exe" 0x8160 ($runtime + 'libgcc_s_seh-1.dll')
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: a.exe imports libgcc_s_seh-1.dll' }
    'program-stale-gnu-build' = { param($copy)
        New-Program "$copy/a.exe" 0x8160 'KERNEL32.dll', 'msvcrt.dll'
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") @(
            'program: a.exe imports msvcrt.dll', 'program: a.exe does not import the Universal C Runtime') }
    'program-own-library' = { param($copy)
        New-Program "$copy/a.exe" 0x8160 ($runtime + 'bevy_dylib.dll')
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: a.exe lacks bevy_dylib.dll beside it'
        New-Program "$copy/bevy_dylib.dll" 0x8160 $runtime
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") @()
        New-Program "$copy/bevy_dylib.dll" 0x8140 'KERNEL32.dll', 'msvcrt.dll'
        Assert-Findings (Get-ProgramFindings "$copy/a.exe") @(
            'program: bevy_dylib.dll imports msvcrt.dll', 'program: bevy_dylib.dll does not import the Universal C Runtime',
            'program: bevy_dylib.dll has header flags 0x8140') }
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
    'compiler-host' = { Assert-Findings @(& "$rust/bin/rustc.exe" -vV | Where-Object { $_ -like 'host: *' }) "host: $($pin.Target)" }
    'graph' = { Assert-Findings (Get-GraphFindings (Get-Graph)) @() }
    'graph-steam' = { Assert-Findings (Get-GraphFindings (Get-Graph '--features', 'wreckshop/steam')) @() }
    'program-host' = { Assert-Findings (Get-ProgramFindings "$data/build/debug/wreckshop.exe") @() }
    'program-worker' = { Assert-Findings (Get-ProgramFindings "$data/build/debug/wreckshop-worker.exe") @() }
}

$suites = if ($Source) { 'target-source' } else { 'target-source', 'target-installed' }
$executed = @()
$failed = @()
try {
    foreach ($cases in @($sourceCases) + @(if (!$Source) { $installedCases })) {
        foreach ($name in $cases.Keys) {
            try { & $cases[$name] "$fixture/$name"; Write-Output "PASS $name" }
            catch { $failed += $name; Write-Output "FAIL $name"; Write-Output $_.Exception.Message }
            $executed += $name
        }
    }
} finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
$expected = @($inventory.Suites | Where-Object Id -cin $suites | ForEach-Object Cases)
$problems = @(Compare-Cases $expected $executed)
if ($failed -or $problems) { throw "Target checks failed: $(@($failed) + $problems -join ', ')" }
Write-Output "LLVM target verified: $($executed.Count) of $($expected.Count) cases$(if ($Source) { ', source only' })."
