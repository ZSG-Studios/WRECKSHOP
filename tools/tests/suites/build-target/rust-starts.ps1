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
# Frozen independently of the scanner. Include compiler references in fixtures
# and deferred platform adapters. Inventory does not imply qualification.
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
    'tools/wreckshop.ps1: Invoke-Cargo "$rust/bin/cargo.exe" $flags'
    'tools/live/roles.ps1: $version = @(& "$rust/bin/rustc.exe" -vV)'
    'tools/live/roles.ps1: $cargo = "$rust/bin/cargo.exe"'
    'tools/live/roles.ps1: $cargo = "$rust/bin/cargo.exe"'
    'tools/tests/suites/launch-trial-rust/harness.ps1: Invoke-Cargo "$rust/bin/cargo.exe" ($selection.Arguments + $selection.Cases) 2>&1 |'
    'tools/tests/suites/gameplay-simulator/run.ps1: $compiler = "$rust/bin/rustc.exe"'
    'tools/tests/suites/gameplay-simulator/run.ps1: $receipt.build.toolSha256 = @{ rustc = $toolHashes[0]; linker = $toolHashes[1] }'
    'tools/tests/suites/native-rust.ps1: Invoke-Cargo "$rust/bin/cargo.exe" $arguments 2>&1 | ForEach-Object { [string]$_ } |'
    'tools/linux/setup.ps1: ''rust/bin/cargo'', ''rust/bin/rustc'', ''rust/bin/rustdoc'', "rust/lib/rustlib/$rustTarget/bin/rust-lld",'
    'tools/linux/setup.ps1: Expand-PinnedTar $archives.rustc "$stage/rust" 2 "rustc-$native/rustc"'
    'tools/linux/setup.ps1: Expand-PinnedTar $archives.cargo "$stage/rust/bin" 3 "cargo-$native/cargo/bin/cargo"'
    'tools/linux/setup.ps1: $probe = if ($path.EndsWith(''/rustc'')) { ''-vV'' } else { ''--version'' }'
    'tools/linux/setup.ps1: $standard = & "$tools/rust/bin/rustc" --print target-libdir --target $target'
    'tools/linux/cpu-context.ps1: $cargoHome = "$data/cargo"'
    'tools/linux/cpu-context.ps1: $start.Environment[''RUSTC''] = "$tools/rust/bin/rustc"'
    'tools/linux/cpu-context.ps1: $cargo = "$tools/rust/bin/cargo"'
    'tools/tests/suites/build-linux-cpu/cases/check-rust-worker.ps1: Invoke-LinuxCpuProcess (New-HeadlessProcess "$tools/rust/bin/rustc" $arguments) ''Linux Rust guest compilation'''
    'tools/workflow/process-preflight.ps1: $native = ''cargo.exe'',''rustc.exe'',''xmake.exe'',''wreckshop.exe'',''wreckshop-worker.exe'',''wreckshop-client-incompatible.exe'''
    'tools/tests/suites/launch-preflight/fixtures.ps1: $ordinary = New-SyntheticRow ''cargo.exe'' $outside $commandText'
    'tools/tests/suites/launch-preflight/fixtures.ps1: $collision = New-SyntheticRow ''rustc.exe'' "$foreignRoot-extra\tool" $commandText'
    'tools/tests/suites/launch-preflight/fixtures.ps1: $badRow = New-SyntheticRow ''cargo.exe'' 1234 $commandText'
    'tools/tests/suites/launch-preflight/cases/omitted-path.ps1: Confirm-SyntheticInventory -Rows @([pscustomobject]@{ProcessId=$otherId;Name=''cargo.exe'';CommandLine=$foreignRoot}) -ExpectedReason ''missing-ExecutablePath'''
    'tools/tests/suites/launch-preflight/cases/native-command.ps1: Confirm-SyntheticInventory -Rows @((New-SyntheticRow ''CARGO.EXE'' $outside "$commandText $foreignRoot")) -ExpectedReason ''conflict'''
    'tools/tests/suites/launch-preflight/cases/blank-path.ps1: Confirm-SyntheticInventory -Rows @((New-SyntheticRow ''cargo.exe'' '' '' $commandText)) -ExpectedReason ''missing-ExecutablePath'''
    'tools/tests/suites/build-target/fixtures.ps1: foreach ($file in "$installed/bin/cargo.exe", "$installed/bin/rustc.exe", "$installed/lib/libcore.rlib",'
    'tools/tests/suites/build-target/cases/compiler-host.ps1: $version = @(& "$rust/bin/rustc.exe" -vV)'
    'tools/tests/suites/build-target/cases/compile-changed-compiler.ps1: [IO.File]::WriteAllText("$installed/bin/rustc.exe", ''gnu'')'
    'tools/tests/suites/build-target/cases/git-in-shared-folder.ps1: $pinned = ''cargo.exe'', ''rustc.exe'', ''zig.exe'', ''node.exe'', ''xmake.exe'', ''clang.exe'', ''dotnet.exe'', ''zig.cmd'''
    'tools/tests/suites/build-target/cases/version-refused-toolchain.ps1: Copy-Item -LiteralPath "$([Environment]::SystemDirectory)/whoami.exe" -Destination "$rust/bin/rustc.exe"'
    'tools/tests/suites/build-target/cases/version-refused-toolchain.ps1: $answer = try { Get-ToolVersion "$rust/bin/rustc.exe" ''--version'' } catch { $_.Exception.Message }'
)
