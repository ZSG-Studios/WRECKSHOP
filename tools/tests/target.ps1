#Requires -Version 7.2
# Prove that Windows uses only the pinned LLVM tools. -Source skips what needs a finished build.
# -Work and -Last are for this script alone: the folder where its own helpers take cases and leave results,
# and the helper that runs the last case.
param([switch] $Source, [string] $Work, [switch] $Last)
$ErrorActionPreference = 'Stop'
$toolsDirectory = Split-Path -Parent $PSScriptRoot
. "$toolsDirectory/discovery.ps1"
. "$toolsDirectory/workspace.ps1"
. "$toolsDirectory/windows/toolchain.ps1"
. "$toolsDirectory/windows/target.ps1"
. "$toolsDirectory/windows/archives.ps1"
. "$toolsDirectory/engine/suites.ps1"
$inventory = Get-Inventory

$files = @(git -C $root ls-files --cached --others --exclude-standard)
if ($LASTEXITCODE -or !$files) { throw 'Cannot list the source files.' }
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

# A copy whose setup runs for real, except that an archive only prints what was asked for and leaves its probe.
function New-Setup([string] $Copy) {
    Edit-Tooling "$Copy/tree" 'tools/cargo.ps1' 'throw' 'throw'
    Add-Content -LiteralPath "$Copy/tree/tools/windows/toolchain.ps1" -Value @'

$realArchive = ${function:Install-ToolArchive}
function Install-ToolArchive($Name, $Url, $Hash, $Destination, $Probe, $Strip, $Member, $FileName, $Size) {
    if ($env:WRECK_REAL_ARCHIVE -and $Name -like "*$env:WRECK_REAL_ARCHIVE") { & $realArchive @PSBoundParameters; return }
    [Console]::WriteLine("$Name $Url $Size $Hash")
    $file = "$Destination/$($Probe.Replace('*', '0'))"
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $file))
    [IO.File]::WriteAllText($file, $Name)
}
function Install-ToolPackage { }
function New-ImportLibrary { }
function Invoke-Compiler { [IO.File]::WriteAllText($args[-1], '') }
'@
    # The workspace clears settings it does not know, so let this one through in the copy.
    Edit-File "$Copy/tree/tools/workspace.ps1" 'CARGO_BUILD_JOBS|' 'WRECK_REAL_ARCHIVE|CARGO_BUILD_JOBS|'
}

# The archives that setup asked for, then the message if it stopped. -Real reads one archive for real.
function Invoke-Setup([string] $Copy, [string] $Options, [string] $Real) {
    pwsh -NoProfile -Command "`$env:WRECK_REAL_ARCHIVE = '$Real'
        try { & '$Copy/tree/tools/wreckshop.ps1' setup -Offline $Options *>&1 | Where-Object { `$_ -like 'refused*' } } catch { `$_.Exception.Message }" |
        # Setup's reason for replacing a folder is not an archive.
        Where-Object { $_ -notlike 'missing folder *' -and $_ -notlike '* was installed from other pins' }
}

# A root manifest and engine folders for every patch row and suite, with no source in them.
function New-EngineTree([string] $Tree, [string] $Rows) {
    Add-File "$Tree/Cargo.toml" ($Rows ? "[patch.crates-io]`n$Rows`n" : [IO.File]::ReadAllText("$root/Cargo.toml"))
    $folders = [regex]::Matches([IO.File]::ReadAllText("$root/Cargo.toml"), '"(engine/[^"]+)"') | ForEach-Object { $_.Groups[1].Value }
    foreach ($folder in $folders) { Add-File "$Tree/$folder/Cargo.toml" }
}

# A checkout whose engine-suite runs for real, except that a script stands in for cargo.exe. The script notes
# its arguments and proxies, then prints $Tree for `cargo tree` and runs $Run for anything else.
function New-EngineCheckout([string] $Copy, [string] $Tree, [string] $Run) {
    Edit-Tooling "$Copy/tree" 'tools/engine/suites.ps1' '@("$rust/bin/cargo.exe")' '@((Get-Process -Id $PID).Path, "-NoProfile", "-File", "$root/cargo.ps1")'
    Limit-OutsideConfigs $Copy
    [void](Add-Toolchain $Copy)
    New-EngineTree "$Copy/tree"
    foreach ($file in 'Cargo.lock', 'xmake.lua') { Add-File "$Copy/tree/$file" }
    Add-File "$Copy/tree/.gitignore" ".data/`n"
    # The compilers are text files here. Never start one.
    Add-Content -LiteralPath "$Copy/tree/tools/runs.ps1" -Value "function Get-ToolVersion { 'stand-in' }"
    Add-File "$Copy/tree/cargo.ps1" ("`$started = `"`$(`$args -join ' ')`n`$env:HTTPS_PROXY|`$env:HTTP_PROXY|`$env:ALL_PROXY|`$env:NO_PROXY|`$env:CARGO_NET_OFFLINE|`$env:RUST_LOG`n`"`n" +
        "[IO.File]::AppendAllText('$Copy/started.txt', `$started)`nif (`$args -ccontains 'tree') { @'`n$Tree`n'@; exit }`n$Run`n")
    Invoke-Git "$Copy/tree" init -q
    Invoke-Git "$Copy/tree" add -A
    Invoke-Git "$Copy/tree" commit -q -m control
}

# The launcher's last message, or nothing when it passed.
function Invoke-EngineCopy([string] $Copy, [string] $Options) {
    pwsh -NoProfile -Command "`$env:HTTP_PROXY = 'http://outside'; `$env:ALL_PROXY = 'http://outside'; `$env:NO_PROXY = '*'; `$env:RUST_LOG = 'trace'
        try { & '$Copy/tree/tools/wreckshop.ps1' engine-suite $Options *> '$Copy/console.txt' } catch { [Console]::WriteLine('ANSWER ' + `$_.Exception.Message) }" |
        Where-Object { $_ -clike 'ANSWER *' } | ForEach-Object { $_.Substring(7) }
}
# Gives a suite in the copy this list of tests.
function Set-EngineNames([string] $Copy, [string] $Suite, [string[]] $Lines) {
    $folder = "$Copy/tree/tools/engine"
    $file = "$folder/names/$Suite.tsv"
    $before = (Get-FileHash -LiteralPath $file).Hash
    [IO.File]::WriteAllText($file, ($Lines -join "`n") + "`n")
    Edit-File "$folder/suites.psd1" "Names = '$before'" "Names = '$((Get-FileHash -LiteralPath $file).Hash)'"
}
function Get-EngineReceipt([string] $Copy, [string] $Subject) {
    $file = Get-ChildItem -LiteralPath "$Copy/tree/.data/validation/$Subject" -Filter result.json -Recurse | Sort-Object FullName | Select-Object -Last 1
    Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
}
function Get-Refusal([scriptblock] $Action) { try { [void]@(& $Action); 'accepted' } catch { $_.Exception.Message } }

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
    'tools/engine/suites.ps1: $keys = ''Subject'', ''Manifest'', ''Lock'', ''Cargo'', ''Test'', ''Patch'', ''Debug'', ''Wasi'', ''Minutes'', ''Names'''
    'tools/engine/suites.ps1: $tree = [ProcessTree]::new([string[]](@("$rust/bin/cargo.exe") + $args), $root, "$log.log", $errors)'
    'tools/engine/suites.ps1: $receipt = New-RunReceipt $Suite.Subject (@(''cargo'') + $settings + $arguments)'
    'tools/engine/suites.ps1: $receipt.build.compiler = Get-ToolVersion "$rust/bin/rustc.exe" ''--version'''
    'tools/notices.ps1: if (!$CargoHome) { $CargoHome = Join-Path $data ''cache/cargo'' }'
    'tools/notices.ps1: $output = Invoke-Cargo "$rust/bin/cargo.exe" ($Arguments + ''--locked'', ''--offline'')'
    'tools/tests/world.ps1: $receipt.build.compiler = Get-ToolVersion "$rust/bin/rustc.exe" ''--version'''
    'tools/windows/setup.ps1: cargo = ''bin/cargo.exe'''
    'tools/windows/setup.ps1: rustc = ''bin/rustc.exe'''
    'tools/windows/setup.ps1: Invoke-Compiler "$rust/bin/rustc.exe" --edition 2024 -C "linker=$env:CARGO_TARGET_X86_64_PC_WINDOWS_GNULLVM_LINKER" `'
    'tools/workspace.ps1: Invoke-Cargo Invoke-Compiler (@("$rust/bin/cargo.exe") + $Arguments)'
    'tools/workspace.ps1: $pinned = ''cargo'', ''rustc'', ''rustdoc'', ''rust-lld'', ''zig'', ''zig-cc'', ''zig-cxx'', ''zig-ar'', ''node'', ''xmake'', ''clang'', ''dotnet'''
    'tools/workspace.ps1: foreach ($dir in ''build'',''cache/cargo'',''tmp'') {'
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

    'setup-engine-tests' = { param($copy)
        New-Setup $copy
        $rustNames = 'cargo', 'rustc', 'rustfmt', 'rust-std', 'rust-mingw', 'wasm-std'
        # Copied by hand from the reviewed download list.
        $source = 'https://static.rust-lang.org/dist/2026-12-24/rust-std-1.101.0'
        $engine = @(
            "wasm32-wasip1 $source-wasm32-wasip1.tar.xz 24772452 1c3f2ed2d67298a7eb30cda94c782005558855d56c8ef64990301a656f4bce62"
            "wasm32-wasip2 $source-wasm32-wasip2.tar.xz 25608180 770077f904cdcb0b10b07d5906c892547c220b540695f5a5563263e24de94c50"
            "wasm32-wasip3 $source-wasm32-wasip3.tar.xz 25760224 360b82c4ca8b01a3b9f54173fbb87a9ea004eca0ac9ad0ba65b19f877b6704bf")
        $plain = @(Invoke-Setup $copy)
        Assert-Findings @($plain | ForEach-Object { $_.Split(' ')[0] }) $rustNames
        if ("$plain" -match 'wasip') { throw 'Plain setup names the engine test libraries.' }
        Assert-Findings (Invoke-Setup $copy) @()
        $both = @(Invoke-Setup $copy '-EngineTests')
        Assert-Findings @($both | Where-Object { $_ -match 'wasip' }) $engine
        Assert-Findings @($both | Where-Object { $_ -notmatch 'wasip' } | ForEach-Object { $_.Split(' ')[0] }) $rustNames
        # Neither form installs an intact folder again, and plain setup keeps the extra libraries.
        Assert-Findings (Invoke-Setup $copy '-EngineTests') @()
        Assert-Findings (Invoke-Setup $copy) @()
        $doctor = { @(pwsh -NoProfile -Command "try { & '$copy/tree/tools/wreckshop.ps1' doctor } catch { `$_.Exception.Message }") -join "`n" -split "`r?`n" |
            Where-Object { $_ -notlike 'missing folder *' } | ForEach-Object { $_ -replace '(?<= file ).*/tools/rust/[^/]+/' } }
        Assert-Findings (& $doctor) 'Run setup --engine-tests.'
        $library = (Get-Item -Path "$copy/tree/.data/tools/rust/*/lib/rustlib/wasm32-wasip2/lib/libcore-*.rlib").FullName
        [IO.File]::WriteAllText($library, 'changed')
        Assert-Findings (& $doctor) 'changed file lib/rustlib/wasm32-wasip2/lib/libcore-0.rlib', 'Run setup --engine-tests.' }
    'setup-engine-tests-refused' = { param($copy)
        New-Setup $copy
        [void]@(Invoke-Setup $copy)
        $archive = "$copy/tree/.data/cache/downloads/rust-std-1.101.0-wasm32-wasip1.tar.xz"
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $archive))
        # The real installer reads this one archive. It has the right size, then a wrong one with the right hash.
        $file = [IO.File]::Create($archive); $file.SetLength(24772452); $file.Dispose()
        $answer = @(Invoke-Setup $copy '-EngineTests' wasip1)[-1]
        if ($answer -cnotlike 'Checksum mismatch for cached file *rust-std-1.101.0-wasm32-wasip1.tar.xz') { throw "$answer" }
        [IO.File]::WriteAllText($archive, 'short')
        Edit-File "$copy/tree/tools/windows/rust.psd1" '1c3f2ed2d67298a7eb30cda94c782005558855d56c8ef64990301a656f4bce62' (Get-FileHash -LiteralPath $archive).Hash.ToLower()
        $answer = @(Invoke-Setup $copy '-EngineTests' wasip1)[-1]
        if ($answer -cnotlike 'Wrong size for cached file *rust-std-1.101.0-wasm32-wasip1.tar.xz') { throw "$answer" }
        # Both refusals left the plain installation as it was.
        Assert-Findings (Invoke-Setup $copy) @() }

    'engine-suite-commands' = {
        # Copied by hand from Engine's reviewed table. R3, R12 and R13 run in our own workspace.
        $bevy = '-p bevy_math -p bevy_mesh -p bevy_reflect -p bevy_ecs -p bevy_transform -p bevy_tasks --features bevy_tasks/multi_threaded,bevy_ecs/multi_threaded,bevy_transform/multi_threaded,bevy_asset/multi_threaded,bevy_ecs/serialize,bevy_mesh/serialize'
        $lightyear = '-p lightyear -p lightyear_crossbeam -p lightyear_link -p lightyear_udp -p lightyear_websocket -p lightyear_webtransport -p lightyear_connection -p lightyear_p2p -p lightyear_raw_connection -p lightyear_netcode -p lightyear_core -p lightyear_sync -p lightyear_utils -p lightyear_frame_interpolation -p lightyear_inputs -p lightyear_inputs_native -p lightyear_inputs_bei -p lightyear_deterministic_replication -p lightyear_replication -p lightyear_prediction -p lightyear_interpolation -p lightyear_serde -p lightyear_transport -p lightyear_messages -p lightyear_tools --features lightyear/udp,lightyear/netcode,lightyear_udp/server,lightyear_udp/p2p,lightyear_udp/lobby,lightyear_transport/compression_lz4,lightyear_deterministic_replication/p2p,lightyear_inputs_bei/client,lightyear_websocket/server,lightyear_webtransport/server,lightyear_webtransport/client,lightyear_tools/cli,lightyear_inputs/prediction'
        $commands = [ordered]@{
            'bevy' = "test --offline --locked --manifest-path R/engine/bevy/Cargo.toml --no-fail-fast $bevy"
            'bevy-render' = 'build --offline --locked --manifest-path R/engine/bevy/Cargo.toml -p bevy_render --features bevy_render/multi_threaded,bevy_ecs/multi_threaded,bevy_asset/multi_threaded'
            'rapier3d' = 'test --offline --locked --manifest-path R/engine/rapier/bindings/bevy_rapier/Cargo.toml --no-fail-fast -p bevy_rapier3d --features bevy/multi_threaded'
            'rapier2d' = 'test --offline --locked --manifest-path R/engine/rapier/bindings/bevy_rapier/Cargo.toml --no-fail-fast -p bevy_rapier2d --features bevy/multi_threaded'
            'replicon' = 'test --offline --locked --manifest-path R/engine/bevy_replicon/Cargo.toml --no-fail-fast -p bevy_replicon --all-features --features bevy/multi_threaded'
            'lightyear' = "test --offline --locked --manifest-path R/engine/lightyear/Cargo.toml --no-fail-fast $lightyear -- --test-threads=1"
            'lightyear-tests' = 'test --offline --locked --manifest-path R/engine/lightyear/Cargo.toml --no-fail-fast -p lightyear_tests --no-default-features --features std,test_utils,p2p,p2p_websocket,p2p_webtransport,webtransport -- --test-threads=1'
            'wasmtime' = 'test --offline --locked --manifest-path R/engine/wasmtime/Cargo.toml --no-fail-fast -p wasmtime'
            'wasmtime-all' = 'test --offline --locked --manifest-path R/engine/wasmtime/Cargo.toml --no-fail-fast -p wasmtime-cli --test all'
            'wasmtime-no-traps' = 'test --offline --locked --manifest-path R/engine/wasmtime/Cargo.toml --no-fail-fast -p wasmtime-cli --test disable_host_trap_handlers'
        }
        $suites = Import-PowerShellDataFile "$toolsDirectory/engine/suites.psd1"
        $minutes = @{
            'bevy' = 60; 'bevy-render' = 15; 'rapier3d' = 40; 'rapier2d' = 40; 'replicon' = 30; 'lightyear' = 30
            'lightyear-tests' = 30; 'wasmtime' = 60; 'wasmtime-all' = 60; 'wasmtime-no-traps' = 20
        }
        Assert-Findings @($suites.Keys) @($commands.Keys)
        Assert-Findings (Get-SuiteFindings $root $suites) @()
        foreach ($name in $commands.Keys) {
            Assert-Findings ((Get-SuiteArguments 'R' $suites[$name]) -join ' ') $commands[$name]
            Assert-Findings $suites[$name].Minutes $minutes[$name]
            $subject = $suites[$name].Subject
            if (!($inventory.Subjects | Where-Object { $_.Id -ceq $subject -and $_.State -eq 'current' })) { throw "expected.psd1 lacks $subject" }
        }
        Assert-Findings ((Get-SuiteArguments 'R' $suites['wasmtime'] -List) -join ' ') "$($commands['wasmtime']) -- --list"
        Assert-Findings ((Get-SuiteArguments 'R' $suites['lightyear-tests'] -List) -join ' ') "$($commands['lightyear-tests']) --list" }
    'engine-suite-settings' = {
        $settings = @("patch.crates-io.bevy_replicon.path='R/engine/bevy_replicon'", "patch.crates-io.bevy.path='R/engine/bevy'") +
            @('app', 'color', 'curve', 'derive', 'diagnostic', 'ecs', 'input', 'log', 'math', 'platform', 'ptr', 'reflect', 'shape', 'state',
                'text', 'time', 'transform', 'ui', 'ui_widgets', 'utils', 'winit' | ForEach-Object { "patch.crates-io.bevy_$_.path='R/engine/bevy/crates/bevy_$_'" })
        if ($settings.Count -ne 23) { throw 'The expected list has 23 rows.' }
        $suites = Import-PowerShellDataFile "$toolsDirectory/engine/suites.psd1"
        foreach ($name in $suites.Keys) {
            $expected = @(if ($name -match '^(rapier|replicon|lightyear)') { $settings }) + @(if ($name -match '^rapier') { 'profile.dev.debug=1' })
            $actual = @(Get-SuiteSettings $root $suites[$name])
            for ($index = 0; $index -lt $actual.Count; $index += 2) { if ($actual[$index] -cne '--config') { throw "$name passes $($actual[$index])" } }
            $values = @($actual | Where-Object { $_ -cne '--config' } | ForEach-Object { $_.Replace($root.Replace('\', '/'), 'R') })
            if (($values -join "`n") -cne ($expected -join "`n") -or $actual.Count -ne 2 * $expected.Count) { throw "$name has other settings: $($values -join ' ')" }
        } }
    'engine-suite-unknown' = { param($copy)
        New-EngineCheckout $copy
        foreach ($name in 'engine/rapier', '../rapier3d', 'Rapier3d', '') {
            $answer = "$(Invoke-EngineCopy $copy "-Suite '$name'")"
            if (!$answer.StartsWith("Unknown engine suite '$name'. Choose one of: bevy, ")) { throw $answer }
        }
        foreach ($option in 'extra', '-Offline', '-Steam', '-Rebuild') {
            if ("$(Invoke-EngineCopy $copy "-Suite rapier3d $option")" -cnotmatch '^(engine-suite takes only |-Steam applies )') { throw "accepted $option" }
        }
        if (Test-Path -LiteralPath "$copy/started.txt") { throw 'Cargo was started.' } }
    'engine-suite-typed-config' = { param($copy)
        New-EngineCheckout $copy
        $table = "$copy/tree/tools/engine/suites.psd1"
        $text = [IO.File]::ReadAllText($table)
        $planted = @("'-p', 'bevy_rapier3d'", "'--config', 'build.rustc-wrapper=x', '-p', 'bevy_rapier3d'"),
            @("'-p', 'bevy_rapier3d'", "'--config=build.rustc-wrapper=x', '-p', 'bevy_rapier3d'"),
            @("Test = @('--test-threads=1')", "Test = @('--config', 'x')")
        foreach ($pair in $planted) {
            [IO.File]::WriteAllText($table, $text)
            Edit-File $table $pair[0] $pair[1]
            Assert-Findings (Invoke-EngineCopy $copy '-Suite rapier3d') 'Drop --config. It can replace the compiler or the linker.'
        }
        if (Test-Path -LiteralPath "$copy/started.txt") { throw 'Cargo was started.' }
        # A person's arguments never become settings.
        Assert-Findings (Get-CargoAnswers $copy "build -Settings --config") 'Drop --config. It can replace the compiler or the linker.' }
    'engine-table-entry' = { param($copy)
        New-EngineTree $copy
        [void](New-Item -ItemType Junction -Path "$copy/engine/linked" -Target "$copy/engine/bevy")
        Add-File "$copy/game/Cargo.toml"
        $base = @{
            Subject = 'engine/x/y'; Manifest = 'engine/bevy/Cargo.toml'; Lock = 'A34B7F68DB400F746F746DB33220E4DE20B5C6D331D7871DB8E3D8BBE54E2C41'
            Cargo = 'build', '-p', 'bevy'; Test = @(); Patch = $true; Debug = $false; Wasi = $false; Minutes = 5; Names = 'none'
        }
        $change = { param($key, $value) $entry = $base.Clone(); $entry[$key] = $value; @(Get-SuiteFindings $copy @{ planted = $entry }) }
        Assert-Findings (& $change 'Minutes' 6) @()
        Assert-Findings (& $change 'Env' 'x') 'suite planted: unknown key Env'
        foreach ($manifest in 'Cargo.toml', 'game/Cargo.toml', 'engine/../game/Cargo.toml', 'engine/bevy/../../game/Cargo.toml', '../Cargo.toml', "$copy/engine/bevy/Cargo.toml") {
            $reason = if ($manifest -ceq 'Cargo.toml') { 'does not name a Cargo.toml' } else { 'is not a plain path under engine/' }
            Assert-Findings (& $change 'Manifest' $manifest) "suite planted: manifest $manifest $reason"
        }
        Assert-Findings (& $change 'Manifest' 'engine/linked/Cargo.toml') 'suite planted: manifest engine/linked/Cargo.toml goes through the link linked'
        Assert-Findings (& $change 'Manifest' 'engine/none/Cargo.toml') 'suite planted: manifest engine/none/Cargo.toml lacks none'
        Assert-Findings (& $change 'Cargo' @('run', '-p', 'bevy')) 'suite planted: command run'
        Assert-Findings (& $change 'Cargo' @('build', '--manifest-path', 'x')) 'suite planted: argument --manifest-path', 'suite planted: argument x'
        Assert-Findings (& $change 'Cargo' @('build', '-p', '--invert')) 'suite planted: value --invert after -p'
        Assert-Findings (& $change 'Cargo' @('build', '-p', 'bevy', '--features', '-x', '--test', '--all')) 'suite planted: value -x after --features', 'suite planted: value --all after --test'
        Assert-Findings (& $change 'Cargo' @('build', '-p')) 'suite planted: value  after -p'
        Assert-Findings (& $change 'Test' @('--ignored')) 'suite planted: test argument --ignored'
        $list = 'suite planted: its file in tools/engine/names is not the one with this hash'
        Assert-Findings (& $change 'Names' 'A34B') $list
        Assert-Findings (& $change 'Cargo' @('test', '-p', 'bevy')) $list
        $other = 'suite planted: its file in tools/engine/locks is not the one with this hash'
        Assert-Findings (& $change 'Lock' 'none') $other
        Assert-Findings (& $change 'Manifest' 'engine/lightyear/Cargo.toml') $other
        Assert-Findings (& $change 'Minutes' 0) 'suite planted: Minutes must be a positive number' }
    'engine-patch-rows' = { param($copy)
        $good = 'bevy = { path = "engine/bevy" }'
        New-EngineTree $copy $good
        Assert-Findings @((Get-PatchRows $copy).Keys) 'bevy'
        [void](New-Item -ItemType Junction -Path "$copy/engine/linked" -Target "$copy/engine/bevy/crates")
        Add-File "$copy/x/Cargo.toml"
        $rows = [ordered]@{
            'x = { path = "../x" }' = '../x is not a plain path under engine/'
            'x = { path = "engine/../x" }' = 'engine/../x is not a plain path under engine/'
            'x = { path = "engine/./bevy" }' = 'engine/./bevy is not a plain path under engine/'
            "x = { path = `"$($copy.Replace('\', '/'))/engine/bevy`" }" = "$($copy.Replace('\', '/'))/engine/bevy is not a plain path under engine/"
            'x = { path = "engine/linked/bevy_ecs" }' = 'engine/linked/bevy_ecs goes through the link linked'
            'x = { path = "engine/none" }' = 'engine/none lacks none'
            'x = { path = "engine/bevy", version = "1" }' = ''
            'x = { git = "https://example.invalid" }' = ''
            'x = "1"' = ''
            '# a comment' = ''
        }
        foreach ($row in $rows.Keys) {
            [IO.File]::WriteAllText("$copy/Cargo.toml", "[patch.crates-io]`n$good`n$row`n`n[profile.dev]`ndebug = 1`n")
            $reason = if ($rows[$row]) { " ($($rows[$row]))" }
            Assert-Findings (Get-Refusal { Get-PatchRows $copy }) "Cargo.toml: refused patch row: $row$reason"
        }
        foreach ($table in '[patch."crates-io"]', '[patch.crates-io.x]', '["\u0070atch".crates-io]') {
            [IO.File]::WriteAllText("$copy/Cargo.toml", "[patch.crates-io]`n$good`n$table`n")
            Assert-Findings (Get-Refusal { Get-PatchRows $copy }) "Cargo.toml: refused table $table"
        } }
    'engine-graph-registry-crate' = { param($copy)
        # What Cargo prints when a row's version does not fit: the registry's crate, and exit code 0.
        $engine = [IO.Path]::GetFullPath("$copy/tree/engine")
        New-EngineCheckout $copy "bevy_rapier3d v1.0.0 ($engine\rapier\bindings\bevy_rapier\bevy_rapier3d) features=dim3`nbevy v0.20.1 ($engine\bevy) features=`nbevy_ecs v0.20.0 features=multi_threaded,std`nbevy_derive v0.20.1 (proc-macro) ($engine\bevy\crates\bevy_derive) features= (*)`nserde v1.0.0 features=std" 'throw "a test ran"'
        $answer = "$(Invoke-EngineCopy $copy '-Suite rapier3d')"
        if ($answer -cnotmatch '^Engine suite rapier3d fail\. ') { throw $answer }
        $receipt = Get-EngineReceipt $copy 'engine/rapier/3d'
        Assert-Findings "$($receipt.result) $($receipt.error)" "fail graph: bevy_ecs v0.20.0 is not the one under engine/`nNo test ran."
        $started = [IO.File]::ReadAllLines("$copy/started.txt")
        if ($started.Count -ne 2 -or $started[0] -cnotmatch ' tree --offline ') { throw "Started: $started" }
        # Other ways to miss our engine, without a run.
        $suite = @{ Patch = $true; Cargo = 'test', '-p', 'bevy' }
        $other = [IO.Path]::GetFullPath("$copy/elsewhere/bevy")
        Assert-Findings (Get-SuiteGraphFindings "$copy/tree" @("bevy v1.0.0 ($other) features=", 'odd line here') $suite) @(
            'graph: bevy v1.0.0 is not the one under engine/', 'graph: unreadable line odd line here', 'graph: bevy_ecs is missing')
        Assert-Findings (Get-SuiteGraphFindings "$copy/tree" @() @{ Patch = $false; Cargo = 'test', '-p', 'wasmtime' }) 'graph: wasmtime is missing' }
    'engine-suite-run' = { param($copy)
        $engine = [IO.Path]::GetFullPath("$copy/tree/engine")
        $program = '.data\build\debug\build\bevy_rapier3d\0123456789abcdef\out\bevy_rapier3d-0123456789abcdef.exe'
        New-EngineCheckout $copy "bevy_rapier3d v1.0.0 ($engine\rapier\bindings\bevy_rapier\bevy_rapier3d) features=dim3`nbevy v0.20.1 ($engine\bevy) features=`nbevy_ecs v0.20.1 ($engine\bevy\crates\bevy_ecs) features=multi_threaded,std" (
            "[Console]::Error.WriteLine('     Running unittests src\lib.rs ($program)')`nif (`$args -ccontains '--list') { 'a: test'; 'b: test'; ''; '2 tests, 0 benchmarks'; exit }`n" +
            "'test a ... ok'; 'test b ... ignored, slow'; 'test result: ok. 1 passed; 0 failed; 1 ignored; 0 measured; 0 filtered out; finished in 0.00s'")
        Add-File "$copy/tree/$program"
        Set-EngineNames $copy 'rapier3d' "bevy_rapier3d lib`ta`tok", "bevy_rapier3d lib`tb`tignored"
        $answer = Invoke-EngineCopy $copy '-Suite rapier3d -RunLabel run'
        $receipt = Get-EngineReceipt $copy 'engine/rapier/3d'
        if ($answer) { throw "$answer $($receipt.error)" }
        Assert-Findings "$($receipt.result) $($receipt.exitCode) $($receipt.counts.passed) $($receipt.counts.ignored) $($receipt.skipped[0].what) $($receipt.skipped[0].reason) $($receipt.limitMinutes) $($receipt.listOnly)" 'pass 0 1 1 bevy_rapier3d lib b slow 40 False'
        Assert-Findings @($receipt.logs | ForEach-Object { Split-Path -Leaf $_ }) 'graph.log', 'graph-errors.log', 'test.log'
        # Both starts get the same settings, no network and no way around the proxy.
        $started = [IO.File]::ReadAllLines("$copy/started.txt")
        Assert-Findings $started[1], $started[3] 'http://127.0.0.1:9||||true|', 'http://127.0.0.1:9||||true|'
        $settings = @(Get-SuiteSettings ([IO.Path]::GetFullPath("$copy/tree")) @{ Patch = $true; Debug = $true }) -join ' '
        foreach ($line in $started[0], $started[2]) { if (!$line.StartsWith("$settings t")) { throw "Other settings: $line" } }
        if ($started[0] -cnotmatch ' --target x86_64-pc-windows-gnullvm .* -p bevy_rapier3d --features bevy/multi_threaded$') { throw $started[0] }
        Assert-Findings (Invoke-EngineCopy $copy '-Suite rapier3d -List -RunLabel z-list') @()
        $receipt = Get-EngineReceipt $copy 'engine/rapier/3d'
        Assert-Findings "$($receipt.result) $($receipt.exitCode) $($receipt.counts | ConvertTo-Json -Compress) $($receipt.skipped[0].reason) $($receipt.listOnly)" 'listed 0 {"expected":2,"named":2,"announced":2} --list only names them True'
        # A list needs the same evidence as a run.
        [IO.File]::Delete("$copy/tree/$program")
        [void](Invoke-EngineCopy $copy '-Suite rapier3d -List -RunLabel zy')
        $receipt = Get-EngineReceipt $copy 'engine/rapier/3d'
        Assert-Findings "$($receipt.result) $($receipt.error)" 'fail Receipt lacks a required field: build.artifacts'
        Add-File "$copy/tree/$program"
        # One test gone and another in its place, at the same total. The run and the list both say so.
        Set-EngineNames $copy 'rapier3d' "bevy_rapier3d lib`ta`tok", "bevy_rapier3d lib`tc`tignored"
        foreach ($option in '', '-List') {
            if ("$(Invoke-EngineCopy $copy "-Suite rapier3d $option -RunLabel $('zz' + $option.ToLower())")" -cnotmatch '^Engine suite rapier3d fail') { throw "passed $option" }
            $receipt = Get-EngineReceipt $copy 'engine/rapier/3d'
            Assert-Findings "$($receipt.result) $($receipt.exitCode) $($receipt.error)" "fail 1 extra: bevy_rapier3d lib b`nmissing: bevy_rapier3d lib c"
        } }
    'engine-suite-skipped' = { param($copy)
        # The receipt's skipped entries are a list for no ignored test and for one, not null or a bare entry.
        $engine = [IO.Path]::GetFullPath("$copy/tree/engine")
        $program = '.data\build\debug\build\bevy_rapier3d\0123456789abcdef\out\bevy_rapier3d-0123456789abcdef.exe'
        New-EngineCheckout $copy "bevy_rapier3d v1.0.0 ($engine\rapier\bindings\bevy_rapier\bevy_rapier3d) features=dim3`nbevy v0.20.1 ($engine\bevy) features=`nbevy_ecs v0.20.1 ($engine\bevy\crates\bevy_ecs) features=multi_threaded,std" (
            "[Console]::Error.WriteLine('     Running unittests src\lib.rs ($program)')`nGet-Content -LiteralPath '$copy/output.txt'")
        Add-File "$copy/tree/$program"
        foreach ($ignored in 0, 1, 2) {
            $results = foreach ($index in 1, 2) { if ($index -le $ignored) { 'ignored' } else { 'ok' } }
            [IO.File]::WriteAllLines("$copy/output.txt", [string[]]@("test a ... $($results[0])", "test b ... $($results[1])",
                    "test result: ok. $(2 - $ignored) passed; 0 failed; $ignored ignored; 0 measured; 0 filtered out; finished in 0.00s"))
            Set-EngineNames $copy 'rapier3d' "bevy_rapier3d lib`ta`t$($results[0])", "bevy_rapier3d lib`tb`t$($results[1])"
            Assert-Findings (Invoke-EngineCopy $copy "-Suite rapier3d -RunLabel s$ignored") @()
            $skipped = (Get-EngineReceipt $copy 'engine/rapier/3d').skipped
            Assert-Findings "$($skipped -is [array]) $(@($skipped | Where-Object { $_ }).Count)" "True $ignored"
        } }
    'engine-names-compared' = {
        $expected = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
        foreach ($line in "one lib`tm::a`tok", "one lib`tm::b`tignored", "one lib`tnoisy`tok", "one tests/two.rs`tm::a`tok", "one doc`tsrc/lib.rs - f (line 3)`tok") {
            $program, $name, $result = $line.Split("`t")
            $expected.Add("$program`t$name", $result)
        }
        $good = @(
            '     Running unittests src\lib.rs (.data\build\debug\build\one/0123456789abcdef\out\one-0123456789abcdef.exe)', 'running 3 tests'
            'test m::a - should panic ... ok', 'test m::b ... ignored, slow', 'test noisy ... first words', 'a log line, all ok', 'more', 'ok'
            'test result: ok. 2 passed; 0 failed; 1 ignored; 0 measured; 0 filtered out; finished in 0.00s'
            '     Running tests\two.rs (.data\build\debug\build\one/0123456789abcdef\out\two-0123456789abcdef.exe)', 'running 1 test'
            'test m::a     ... ok', 'test result: ok. 1 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.00s'
            '   Doc-tests one', 'test src\lib.rs - f (line 3) - compile fail ... ok'
            'test result: ok. 1 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.00s')
        # The findings after one line, or one line and its program's total, was changed.
        $after = { param([hashtable] $change)
            $lines = @(for ($index = 0; $index -lt $good.Count; $index++) { if ($change.ContainsKey($index)) { $change[$index] } else { $good[$index] } })
            @(Compare-SuiteTests $expected (Read-SuiteTests $lines))
        }
        Assert-Findings (& $after @{}) @()
        $total = 'test result: ok. {0} passed; {1} failed; {2} ignored; 0 measured; {3} filtered out; finished in 0.00s'
        # One name for another, a letter's case, and one test more.
        Assert-Findings (& $after @{ 2 = 'test m::c ... ok' }) 'extra: one lib m::c', 'missing: one lib m::a'
        Assert-Findings (& $after @{ 2 = 'test m::A ... ok' }) 'extra: one lib m::A', 'missing: one lib m::a'
        Assert-Findings (& $after @{ 2 = 'test m::a ... ok', 'test new ... ok'; 8 = $total -f 3, 0, 1, 0 }) 'extra: one lib new'
        # One twice, with and without another that vanished.
        Assert-Findings (& $after @{ 2 = 'test m::a ... ok', 'test m::a ... ok'; 8 = $total -f 3, 0, 1, 0 }) 'repeated: one lib m::a appears 2 times'
        Assert-Findings (& $after @{ 3 = 'test m::a ... ok'; 8 = $total -f 3, 0, 0, 0 }) 'repeated: one lib m::a appears 2 times', 'missing: one lib m::b'
        # Ignored but should run, run but should be ignored, failed, and cut off before its result.
        Assert-Findings (& $after @{ 2 = 'test m::a ... ignored'; 8 = $total -f 1, 0, 2, 0 }) 'changed: one lib m::a is ignored, expected ok'
        Assert-Findings (& $after @{ 3 = 'test m::b ... ok'; 8 = $total -f 3, 0, 0, 0 }) 'changed: one lib m::b is ok, expected ignored'
        Assert-Findings (& $after @{ 2 = 'test m::a ... FAILED'; 8 = $total -f 1, 1, 1, 0 }) 'changed: one lib m::a is FAILED, expected ok'
        Assert-Findings (& $after @{ 7 = 'FAILED'; 8 = $total -f 1, 1, 1, 0 }) 'changed: one lib noisy is FAILED, expected ok'
        Assert-Findings (& $after @{ 7 = @(); 8 = @() }) 'changed: one lib noisy is unfinished, expected ok', 'results: 2 tests passed but 3 named', 'results: 0 tests ignored but 1 named'
        # A log line after the result, and a test that prints ok itself and then fails.
        Assert-Findings (& $after @{ 7 = 'ok', 'a late log line' }) @()
        Assert-Findings (& $after @{ 7 = 'ok', 'FAILED'; 8 = $total -f 1, 1, 1, 0 }) 'results: 3 tests passed but 4 named', 'results: 1 tests failed but 0 named'
        # The same name in two programs. The other one does not stand in for it.
        Assert-Findings (& $after @{ 11 = @(); 12 = $total -f 0, 0, 0, 0 }) 'missing: one tests/two.rs m::a'
        Assert-Findings (& $after @{ 9 = @() }) 'repeated: one lib m::a appears 2 times', 'missing: one tests/two.rs m::a'
        # A name without its count, a count without its name, and a filter.
        Assert-Findings (& $after @{ 12 = $total -f 0, 0, 0, 0 }) 'results: 3 tests passed but 4 named'
        Assert-Findings (& $after @{ 12 = $total -f 1, 0, 0, 4 }) 'results: 4 tests filtered out'
        Assert-Findings @(Compare-SuiteTests $expected (Read-SuiteTests @())) @($expected.Keys | ForEach-Object { "missing: $($_.Replace("`t", ' '))" })
        # The bin of the package, and a program in a folder without its package.
        $run = Read-SuiteTests '     Running unittests src\bin\three.rs (D:\x\build\debug\build\one\0123456789abcdef\out\three-0123456789abcdef.exe)', 'test a ... ok', '     Running unittests src\lib.rs (x\deps\one-0123456789abcdef.exe)', 'test b ... ok'
        Assert-Findings @($run.Tests.Program) 'one src/bin/three.rs', 'unknown program unittests src\lib.rs (x\deps\one-0123456789abcdef.exe)'
        # --list knows no results. host_segfault lists its tests without a total.
        $list = $good[0], 'm::a: test', 'm::b: test', 'noisy: test', '3 tests, 0 benchmarks', $good[9], 'm::a: test', $good[13], 'src\lib.rs - f (line 3): test', '1 test, 0 benchmarks'
        Assert-Findings @(Compare-SuiteTests $expected (Read-SuiteTests $list -List) -List) @()
        Assert-Findings @(Compare-SuiteTests $expected (Read-SuiteTests ($list -creplace '^noisy', 'other') -List) -List) 'extra: one lib other', 'missing: one lib noisy'
        Assert-Findings @(Compare-SuiteTests $expected (Read-SuiteTests ($list -creplace '^1 test,', '9 tests,') -List) -List) 'results: 5 tests listed but 12 announced' }
    'engine-program-size' = { param($copy)
        $engine = [IO.Path]::GetFullPath("$copy/tree/engine")
        $program = '.data\build\debug\build\bevy_rapier3d\0123456789abcdef\out\bevy_rapier3d-0123456789abcdef.exe'
        New-EngineCheckout $copy "bevy_rapier3d v1.0.0 ($engine\rapier\bindings\bevy_rapier\bevy_rapier3d) features=dim3`nbevy v0.20.1 ($engine\bevy) features=`nbevy_ecs v0.20.1 ($engine\bevy\crates\bevy_ecs) features=multi_threaded,std" (
            "[Console]::Error.WriteLine('     Running unittests src\lib.rs ($program)')`n" +
            "'test a ... ok'; 'test result: ok. 1 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.00s'")
        Set-EngineNames $copy 'rapier3d' "bevy_rapier3d lib`ta`tok"
        Add-File "$copy/tree/$program"
        # A sparse file has the size without the disk space.
        fsutil sparse setflag "$copy/tree/$program" | Out-Null
        if ($LASTEXITCODE) { throw 'Cannot make a sparse file.' }
        foreach ($size in 2147483647, 2147483648) {
            $stream = [IO.File]::OpenWrite("$copy/tree/$program")
            try { $stream.SetLength($size) } finally { $stream.Dispose() }
            [void](Invoke-EngineCopy $copy "-Suite rapier3d -RunLabel n$size")
            $receipt = Get-EngineReceipt $copy 'engine/rapier/3d'
            $expected = if ($size -eq 2147483647) { 'pass ' } else { 'fail program: bevy_rapier3d-0123456789abcdef.exe has 2147483648 bytes, the limit is 2147483647' }
            Assert-Findings "$($receipt.result) $($receipt.error)" $expected
            Assert-Findings $receipt.programBytes.'bevy_rapier3d-0123456789abcdef.exe' $size
        } }
    'engine-names-tracked' = { param($copy)
        # Counted by Engine: all tests, then the ignored ones.
        $counts = [ordered]@{
            'bevy' = '2237 8'; 'lightyear' = '712 47'; 'lightyear-tests' = '209 5'; 'rapier2d' = '102 1'; 'rapier3d' = '108 1'; 'replicon' = '432 0'
            'wasmtime' = '356 15'; 'wasmtime-all' = '1649 25'; 'wasmtime-no-traps' = '1 0'
        }
        Assert-Findings @(Get-ChildItem -LiteralPath "$toolsDirectory/engine/names" -File -Recurse | ForEach-Object Name | Sort-Object) @($counts.Keys | ForEach-Object { "$_.tsv" } | Sort-Object)
        foreach ($name in $counts.Keys) {
            $names = Read-SuiteNames (Get-NamesPath $name)
            Assert-Findings "$name $($names.Count) $(@($names.Values -ceq 'ignored').Count)" "$name $($counts[$name])"
        }
        $file = "$copy/names.tsv"
        foreach ($lines in @("a`tb`tok", "a`tb`tok"), @("a`tb`tignored", "a`tb`tok"), @("b`tb`tok", "a`tb`tok")) {
            Add-File $file ($lines -join "`n")
            Assert-Findings (Get-Refusal { Read-SuiteNames $file }) "$file has a line twice or out of order: $($lines[1])"
        }
        foreach ($line in "a`tb", "a`tb`tfailed", "a`tb `tok", "a`tsrc\b`tok", '') {
            Add-File $file "$line`n"
            Assert-Findings (Get-Refusal { Read-SuiteNames $file }) "$file has an unreadable line: $line"
        }
        Add-File $file
        Assert-Findings (Get-Refusal { Read-SuiteNames $file }) "$file names no test." }
    'engine-graph-threads' = {
        # The bevy suite without bevy_transform/multi_threaded. A package without the feature, or one that is absent, is fine.
        $suite = @{ Patch = $false; Cargo = 'test', '-p', 'bevy_ecs' }
        $tree = 'bevy_ecs v0.20.1 (E) features=multi_threaded,std', 'bevy_math v0.20.1 (M) features=std', 'bevy_transform v0.20.1 (T) features=std,not_multi_threaded'
        $rows = @($tree -creplace '\((.)\)', "($([IO.Path]::GetFullPath("$root/engine"))\`$1)")
        Assert-Findings (Get-SuiteGraphFindings $root $rows $suite) 'graph: bevy_transform is without multi_threaded'
        Assert-Findings (Get-SuiteGraphFindings $root $rows[0, 1] $suite) @()
        foreach ($name in 'asset', 'ecs', 'render', 'tasks', 'transform') {
            Assert-Findings (Get-SuiteGraphFindings $root "bevy_$name v1.0.0 features=" @{ Patch = $false; Cargo = 'test', '-p', "bevy_$name" } | Where-Object { $_ -clike '*multi*' }) "graph: bevy_$name is without multi_threaded"
        } }
    'engine-locks-tracked' = {
        $suites = Import-PowerShellDataFile "$toolsDirectory/engine/suites.psd1"
        $named = @($suites.Values | ForEach-Object { [IO.Path]::GetFullPath((Get-LockSource $_)) } | Sort-Object -Unique)
        Assert-Findings @(Get-ChildItem -LiteralPath "$toolsDirectory/engine/locks" -File -Recurse | ForEach-Object FullName | Sort-Object) $named
        if ($named.Count -ne 5) { throw "$($named.Count) lock files" }
        foreach ($file in $named) {
            $text = [IO.File]::ReadAllText($file)
            if ($text -match '\\|file:|(?<![a-z])[a-z]:/|/home/|/Users/') { throw "$file holds a machine path: $($Matches[0])" }
            Assert-Findings @([regex]::Matches($text, '(?m)^source = .*$').Value | Select-Object -Unique) 'source = "registry+https://github.com/rust-lang/crates.io-index"'
        } }
    'engine-lock-restored' = { param($copy)
        $engine = [IO.Path]::GetFullPath("$copy/tree/engine")
        $lock = "$copy/tree/engine/wasmtime/Cargo.lock"
        $folder = "$copy/tree/.data/tmp/engine-lock"
        # The stand-in notes the lock file it sees. It fails or kills the launcher when a file asks for it.
        New-EngineCheckout $copy "wasmtime v1.0.0 ($engine\wasmtime\crates\wasmtime) features=std" (
            "[IO.File]::AppendAllText('$copy/seen.txt', (Get-FileHash '$lock').Hash + `"``n`")`n" +
            "if (Test-Path '$copy/fail') { [IO.File]::Delete('$copy/fail'); exit 3 }`n" +
            "if (Test-Path '$copy/kill') { [IO.File]::Delete('$copy/kill'); Stop-Process -Id (Get-Process -Id `$PID).Parent.Id -Force; Start-Sleep 60 }`n" +
            "[Console]::Error.WriteLine('     Running unittests src\lib.rs (.data\build\debug\build\wasmtime\0123456789abcdef\out\wasmtime-0123456789abcdef.exe)')`n" +
            "'test a ... ok'; 'test result: ok. 1 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.00s'")
        Add-File "$copy/tree/.data/build/debug/build/wasmtime/0123456789abcdef/out/wasmtime-0123456789abcdef.exe"
        Set-EngineNames $copy 'wasmtime' "wasmtime lib`ta`tok"
        $notice = 'An earlier engine suite was killed before it could put engine/wasmtime/Cargo.lock back. It is back as it was.'
        $run = { param($expected, $told)
            $answer = "$(Invoke-EngineCopy $copy '-Suite wasmtime')"
            if ($answer -cnotmatch $expected) { throw "Expected $expected, got: $answer $([IO.File]::ReadAllText("$copy/console.txt"))" }
            if ([IO.File]::ReadAllText("$copy/console.txt").Contains($notice) -ne $told) { throw "Notice wrong, expected $told" }
        }
        $clean = { if (@(Get-ChildItem -LiteralPath $folder | Where-Object Name -cne 'in-use')) { throw 'A record or copy is left.' } }
        & $run '^$' $false
        if (Test-Path -LiteralPath $lock) { throw 'Our lock file stayed.' }
        & $clean
        [IO.File]::WriteAllText($lock, 'mine')
        Add-File "$copy/fail"
        & $run '^Engine suite wasmtime fail' $false
        Assert-Findings ([IO.File]::ReadAllText($lock)) 'mine'
        & $clean
        # A killed run leaves our file. The next start says so, puts the old one back and runs as usual.
        Add-File "$copy/kill"
        & $run '^$' $false
        $hash = 'A14AF05EC4DCB5285F7ADC968D232A08614A664DE8FE49583E82A86F4C5A7E99'
        Assert-Findings (Get-FileHash $lock).Hash $hash
        & $run '^$' $true
        Assert-Findings (Get-EngineReceipt $copy 'engine/wasmtime/library').repaired $notice
        Assert-Findings ([IO.File]::ReadAllText($lock)) 'mine'
        & $clean
        # Somebody's own change after a kill is never overwritten.
        Add-File "$copy/kill"
        & $run '^$' $false
        [IO.File]::WriteAllText($lock, 'other')
        & $run '^Something else changed engine/wasmtime/Cargo\.lock while a suite used it\. ' $false
        Assert-Findings ([IO.File]::ReadAllText($lock)), ([IO.File]::ReadAllText("$folder/previous.lock")) 'other', 'mine'
        [IO.File]::Delete("$folder/record.txt")
        $open = Enter-EngineLock $folder
        try { & $run '^Another engine suite is running in this checkout\.' $false } finally { $open.Dispose() }
        Assert-Findings ([IO.File]::ReadAllLines("$copy/seen.txt")) @($hash, $hash, $hash, $hash, $hash) }
    'engine-lock-records' = { param($copy)
        New-EngineTree $copy
        $folder = "$copy/lock"
        [void][IO.Directory]::CreateDirectory($folder)
        # Two starts without a restore between them. The second must not take our file for the original.
        $lock = "$copy/engine/bevy/Cargo.lock"
        [IO.File]::WriteAllText($lock, 'mine')
        $suites = Import-PowerShellDataFile "$toolsDirectory/engine/suites.psd1"
        Assert-Findings @(Set-EngineLock $copy $folder $suites['bevy']) @()
        Assert-Findings (Set-EngineLock $copy $folder $suites['bevy']) 'engine/bevy/Cargo.lock'
        Assert-Findings (Get-FileState $lock) $suites['bevy'].Lock
        # The same with another engine in between.
        Assert-Findings (Set-EngineLock $copy $folder $suites['replicon']) 'engine/bevy/Cargo.lock'
        Assert-Findings ([IO.File]::ReadAllText($lock)) 'mine'
        Assert-Findings (Restore-EngineLock $copy $folder) 'engine/bevy_replicon/Cargo.lock'
        if (Test-Path -LiteralPath "$copy/engine/bevy_replicon/Cargo.lock") { throw 'Our lock file stayed.' }
        # A planted record that leads outside through a link, once to delete the file there and once to replace it.
        foreach ($file in 'Cargo.toml', 'Cargo.lock') { Add-File "$copy/outside/$file" 'theirs' }
        [void](New-Item -ItemType Junction -Path "$copy/engine/linked" -Target "$copy/outside")
        $theirs = Get-FileState "$copy/outside/Cargo.lock"
        [IO.File]::WriteAllText("$folder/previous.lock", 'mine')
        foreach ($before in 'none', (Get-FileState "$folder/previous.lock")) {
            [IO.File]::WriteAllLines("$folder/record.txt", [string[]]('engine/linked/Cargo.lock', $theirs, $before, 'complete'))
            foreach ($action in { Restore-EngineLock $copy $folder }, { Set-EngineLock $copy $folder $suites['bevy'] }) {
                Assert-Findings (Get-Refusal $action) "$folder/record.txt names engine/linked/Cargo.lock, whose folder goes through the link linked."
                Assert-Findings ([IO.File]::ReadAllText("$copy/outside/Cargo.lock")) 'theirs'
            }
        }
        [IO.File]::WriteAllLines("$folder/record.txt", [string[]]('engine/../outside/Cargo.lock', $theirs, 'none', 'complete'))
        Assert-Findings (Get-Refusal { Restore-EngineLock $copy $folder }) "$folder/record.txt names engine/../outside/Cargo.lock, which is no engine lock file." }
    'engine-suite-wasi' = { param($copy)
        New-EngineCheckout $copy '' 'throw "a test ran"'
        [void](Invoke-EngineCopy $copy '-Suite wasmtime-no-traps')
        $receipt = Get-EngineReceipt $copy 'engine/wasmtime/no-trap-handlers'
        Assert-Findings "$($receipt.result) $($receipt.error)" 'fail This suite needs the WASI libraries. Run setup --engine-tests.'
        if (Test-Path -LiteralPath "$copy/started.txt") { throw 'Cargo was started.' } }
    'engine-suite-time-limit' = { param($copy)
        $engine = [IO.Path]::GetFullPath("$copy/tree/engine")
        # Cargo starts a program that leaves another one behind and ends, then hangs itself.
        $sleeper = "[IO.File]::WriteAllText('$copy/left.txt', `$PID); Start-Sleep 120"
        $middle = "Start-Process (Get-Process -Id `$PID).Path -NoNewWindow -ArgumentList '-NoProfile', '-File', '$copy/sleeper.ps1'"
        New-EngineCheckout $copy "wasmtime v1.0.0 ($engine\wasmtime\crates\wasmtime) features=std" "pwsh -NoProfile -File '$copy/middle.ps1'`nwhile (!(Test-Path '$copy/left.txt')) { Start-Sleep -Milliseconds 50 }`n[IO.File]::WriteAllText('$copy/hung.txt', `$PID); Start-Sleep 120"
        Add-File "$copy/sleeper.ps1" $sleeper
        Add-File "$copy/middle.ps1" $middle
        Edit-File "$copy/tree/tools/engine/suites.ps1" 'AddMinutes($Suite.Minutes)' 'AddSeconds(10)'
        $clock = [Diagnostics.Stopwatch]::StartNew()
        [void](Invoke-EngineCopy $copy '-Suite wasmtime')
        if ($clock.Elapsed.TotalSeconds -gt 60) { throw "It took $($clock.Elapsed.TotalSeconds) seconds." }
        $receipt = Get-EngineReceipt $copy 'engine/wasmtime/library'
        Assert-Findings "$($receipt.result) $($receipt.error)" 'fail The limit of 60 minutes passed during test. Every process it started was ended.'
        foreach ($file in 'left', 'hung') {
            if (Get-Process -Id ([IO.File]::ReadAllText("$copy/$file.txt")) -ErrorAction Ignore) { throw "The $file process still runs." }
        } }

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
# Its limit is 10 seconds of real time, so it gets the PC to itself.
$alone = 'engine-suite-time-limit'

# Runs one case and leaves its text in a file, complete or not at all. Only the file's ending is the verdict.
function Invoke-Case([string] $Name) {
    $verdict = 'fail'
    $lines = try { & $cases[$Name] "$fixture/$Name"; $verdict = 'pass' } catch { $_.Exception.Message }
    [IO.File]::WriteAllLines("$fixture/results/$Name.partial", [string[]]@($lines))
    [IO.File]::Move("$fixture/results/$Name.partial", "$fixture/results/$Name.$verdict")
}

# A helper takes the next case that nobody has. Only one can create its file. The long cases go first.
if ($Work) {
    foreach ($name in $cases.Keys | Where-Object { ($_ -ceq $alone) -eq $Last } | Sort-Object { $_ -notmatch '^(installed|engine|setup)-' } -Stable) {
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
    # A helper too, since a case that ends its process would end this one without an error.
    $output = @(pwsh @options -Last 2>&1)
    if ($LASTEXITCODE) { $failed += "last helper ended with $LASTEXITCODE $output" }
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
