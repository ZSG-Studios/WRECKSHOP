# Runs one engine test suite from suites.psd1. Rapier, Replicon and Lightyear must be tested against our own
# engines, which takes Cargo settings that a person may not type. This script writes them itself, and in only two forms.

# Why a folder under engine/ is refused, or nothing. The pattern leaves no room for a dot, a drive or a backslash.
function Get-EngineFolderProblem([string] $Root, [string] $Folder) {
    if ($Folder -cnotmatch '\Aengine(/[A-Za-z0-9_-]+)+\z') { return 'is not a plain path under engine/' }
    $path = $Root
    foreach ($name in $Folder.Split('/') + 'Cargo.toml') {
        $path = "$path/$name"
        $item = Get-Item -LiteralPath $path -Force -ErrorAction Ignore
        if (!$item) { return "lacks $name" }
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { return "goes through the link $name" }
    }
}

# The tracked lock file for a suite, the lock file Cargo reads, the list of its tests, and the hash of any of them.
function Get-LockSource([hashtable] $Suite) { "$PSScriptRoot/locks/$($Suite.Manifest -creplace '\Aengine/' -creplace 'toml\z', 'lock')" }
function Get-LockTarget([hashtable] $Suite) { $Suite.Manifest -creplace 'toml\z', 'lock' }
function Get-NamesPath([string] $Name) { "$PSScriptRoot/names/$Name.tsv" }
function Get-FileState([string] $Path) {
    if (Test-Path -LiteralPath $Path -PathType Leaf) { (Get-FileHash -LiteralPath $Path).Hash } else { 'none' }
}

# Everything wrong with the table. Each line names its entry.
function Get-SuiteFindings([string] $Root, [hashtable] $Suites) {
    $keys = 'Subject', 'Manifest', 'Lock', 'Cargo', 'Test', 'Patch', 'Debug', 'Wasi', 'Minutes', 'Names'
    foreach ($name in $Suites.Keys | Sort-Object) {
        $suite = $Suites[$name]
        foreach ($key in $suite.Keys) { if ($key -cnotin $keys) { "suite ${name}: unknown key $key" } }
        foreach ($key in $keys) { if ($key -cnotin $suite.Keys) { "suite ${name}: missing key $key" } }
        if ($suite.Subject -cnotmatch '\Aengine/[a-z0-9_]+/[a-z0-9-]+\z') { "suite ${name}: subject $($suite.Subject)" }
        foreach ($key in 'Patch', 'Debug', 'Wasi') { if ($suite[$key] -isnot [bool]) { "suite ${name}: $key must be true or false" } }
        if ($suite.Minutes -isnot [int] -or $suite.Minutes -lt 1) { "suite ${name}: Minutes must be a positive number" }
        $folder = "$($suite.Manifest)" -creplace '/Cargo\.toml\z', ''
        $problem = if ($folder -ceq $suite.Manifest) { 'does not name a Cargo.toml' } else { Get-EngineFolderProblem $Root $folder }
        if ($problem) { "suite ${name}: manifest $($suite.Manifest) $problem" }
        elseif ((Get-FileState (Get-LockSource $suite)) -cne $suite.Lock) { "suite ${name}: its file in tools/engine/locks is not the one with this hash" }
        $command = @($suite.Cargo)[0]
        $rest = @($suite.Cargo | Select-Object -Skip 1)
        if ($command -cnotin 'test', 'build') { "suite ${name}: command $command" }
        $names = Get-FileState (Get-NamesPath $name)
        if ($suite.Names -cne $names -or ($command -ceq 'test') -ne ($names -cne 'none')) { "suite ${name}: its file in tools/engine/names is not the one with this hash" }
        # The graph check must see the same packages and features, so it has to know every argument.
        for ($index = 0; $index -lt $rest.Count; $index++) {
            if ($rest[$index] -cin '-p', '--features', '--test') {
                # Cargo would read a value such as --invert as an option.
                $option, $value = $rest[$index], $rest[++$index]
                if ($value -cnotmatch '\A[^-]') { "suite ${name}: value $value after $option" }
            }
            elseif ($rest[$index] -cnotin '--no-fail-fast', '--all-features', '--no-default-features') { "suite ${name}: argument $($rest[$index])" }
        }
        foreach ($argument in $suite.Test) { if ($argument -cne '--test-threads=1') { "suite ${name}: test argument $argument" } }
    }
}

# The suite with exactly this name.
function Get-EngineSuite([string] $Root, [string] $Name) {
    $suites = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/suites.psd1"
    if ($Name -cnotin $suites.Keys) { throw "Unknown engine suite '$Name'. Choose one of: $(@($suites.Keys | Sort-Object) -join ', ')." }
    foreach ($suite in $suites.Values) { Assert-CargoArguments (@($suite.Cargo) + @($suite.Test)) }
    $findings = @(Get-SuiteFindings $Root $suites)
    if ($findings) { throw "tools/engine/suites.psd1: $($findings -join '; ')" }
    $suites[$Name].Name = $Name
    return $suites[$Name]
}

# Crate name to folder, from the root manifest's [patch.crates-io] rows. Any other line there is refused.
function Get-PatchRows([string] $Root) {
    $rows = [ordered]@{}
    $inside = $false
    foreach ($line in [IO.File]::ReadAllLines("$Root/Cargo.toml")) {
        if ($line -match '^\s*\[') {
            $inside = $line -ceq '[patch.crates-io]'
            if (!$inside -and $line -match 'patch|\\') { throw "Cargo.toml: refused table $line" }
            continue
        }
        if (!$inside -or !$line.Trim()) { continue }
        if ($line -cnotmatch '\A([A-Za-z0-9_-]+) = \{ path = "([^"\\]+)" \}\z') { throw "Cargo.toml: refused patch row: $line" }
        $name, $folder = $Matches[1], $Matches[2]
        $problem = Get-EngineFolderProblem $Root $folder
        if ($problem) { throw "Cargo.toml: refused patch row: $line ($folder $problem)" }
        $rows[$name] = $folder
    }
    if (!$rows.Count) { throw 'Cargo.toml has no [patch.crates-io] rows.' }
    return $rows
}

# The only settings Cargo ever gets on its command line, and the only two forms.
function Get-SuiteSettings([string] $Root, [hashtable] $Suite) {
    if ($Suite.Patch) {
        if ($Root.Contains("'")) { throw "Engine suites cannot run below a folder with ' in its name: $Root" }
        $rows = Get-PatchRows $Root
        foreach ($name in $rows.Keys) { '--config'; "patch.crates-io.$name.path='$($Root.Replace('\', '/'))/$($rows[$name])'" }
    }
    if ($Suite.Debug) { '--config'; 'profile.dev.debug=1' }
}

function Get-SuiteArguments([string] $Root, [hashtable] $Suite, [switch] $List) {
    $command, $rest = $Suite.Cargo
    $command; '--offline'; '--locked'; '--manifest-path'; "$($Root.Replace('\', '/'))/$($Suite.Manifest)"
    $rest
    $test = @($Suite.Test) + @(if ($List) { '--list' })
    if ($test) { '--'; $test }
}

# `cargo tree` for the same packages and features, one package per line with the features it gets.
function Get-SuiteGraphArguments([string] $Root, [hashtable] $Suite) {
    'tree'; '--offline'; '--locked'; '--manifest-path'; "$($Root.Replace('\', '/'))/$($Suite.Manifest)"
    '--target'; $pin.Target; '--edges'; 'normal,build,dev'; '--prefix'; 'none'; '--format'; '{p} features={f}'
    $cargo = $Suite.Cargo
    for ($index = 1; $index -lt $cargo.Count; $index++) {
        if ($cargo[$index] -cin '-p', '--features') { $cargo[$index]; $cargo[++$index] }
        elseif ($cargo[$index] -cin '--all-features', '--no-default-features') { $cargo[$index] }
    }
}

# Cargo only warns when it ignores a patch, then builds the registry's crate. And without multi_threaded, Bevy
# compiles other code than the game runs. So look at what Cargo resolved.
function Get-SuiteGraphFindings([string] $Root, [string[]] $Tree, [hashtable] $Suite) {
    $rows = Get-PatchRows $Root
    $engine = [IO.Path]::GetFullPath("$Root/engine") + [IO.Path]::DirectorySeparatorChar
    $threaded = 'bevy_asset', 'bevy_ecs', 'bevy_render', 'bevy_tasks', 'bevy_transform'
    $seen = @{}
    # Cargo marks a repeated package with (*).
    foreach ($line in $Tree -creplace ' \(\*\)\z' | Where-Object { $_.Trim() } | Select-Object -Unique) {
        if ($line -cnotmatch '\A([A-Za-z0-9_-]+) (v\S+)( \(proc-macro\))?(?: \((.+?)\))? features=(\S*)\z') { "graph: unreadable line $line"; continue }
        $name, $version, $source, $features = $Matches[1], $Matches[2], $Matches[4], $Matches[5].Split(',')
        $seen[$name] = $true
        if ($rows.Contains($name) -and !"$source".StartsWith($engine, [StringComparison]::OrdinalIgnoreCase)) {
            "graph: $name $version is not the one under engine/"
        }
        if ($name -cin $threaded -and $features -cnotcontains 'multi_threaded') { "graph: $name is without multi_threaded" }
    }
    $required = @(if ($Suite.Patch) { 'bevy', 'bevy_ecs' }) + @(for ($index = 1; $index -lt $Suite.Cargo.Count; $index++) {
            if ($Suite.Cargo[$index - 1] -ceq '-p') { $Suite.Cargo[$index] } })
    foreach ($name in $required) { if (!$seen[$name]) { "graph: $name is missing" } }
}

# Expected result of each test, by "program<tab>name". Every line stands alone and in order, so a review shows each change.
function Read-SuiteNames([string] $Path) {
    $names = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
    $before = ''
    foreach ($line in [IO.File]::ReadAllLines($Path)) {
        if ($line -cnotmatch '\A([^\t\\]+\t[^\t\\]*[^\t\\ ])\t(ok|ignored)\z') { throw "$Path has an unreadable line: $line" }
        $test, $result = $Matches[1], $Matches[2]
        if ([string]::CompareOrdinal($before, $line) -ge 0 -or !$names.TryAdd($test, $result)) { throw "$Path has a line twice or out of order: $line" }
        $before = $line
    }
    if (!$names.Count) { throw "$Path names no test." }
    return , $names
}

# Every test in the output of a run or of --list, with its program, name, result and reason. Then what the programs counted.
function Read-SuiteTests([string[]] $Lines, [switch] $List) {
    $tests = [Collections.Generic.List[object]]::new()
    $counts = if ($List) { [ordered]@{ announced = 0 } } else { [ordered]@{ passed = 0; failed = 0; ignored = 0; filtered = 0 } }
    $program = 'no program'
    # A test that runs alone prints its name first, then whatever it writes, then its result, usually on a line of its own.
    $open = $null
    $last = ''
    $close = { if ($open) { $open.Result = if ($last -cmatch '(ok|FAILED)\z') { $Matches[1] } else { 'unfinished' } } }
    foreach ($line in $Lines) {
        if ($line -cmatch '^\s+(Running|Doc-tests) (.+?)\s*$') {
            $kind, $rest = $Matches[1], $Matches[2]
            . $close
            $open = $null
            # The package only shows in the program's path: <build>/<package>/<hash>/out/<program>-<hash>.exe.
            $program = if ($kind -ceq 'Doc-tests') { "$rest doc" }
            elseif ($rest -cmatch '^(unittests )?(\S+) \(.*[\\/]([^\\/]+)[\\/][0-9a-f]{16}[\\/]out[\\/][^\\/]+\)$') {
                $file = $Matches[2].Replace('\', '/')
                "$($Matches[3]) $(if ($Matches[1] -and $file -cmatch '(^|/)src/lib\.rs$') { 'lib' } else { $file })"
            } else { "unknown program $rest" }
        } elseif ($List) {
            if ($line -cmatch '^(.+): test$') { $tests.Add([pscustomobject]@{ Program = $program; Name = $Matches[1]; Result = 'listed'; Reason = $null }) }
            elseif ($line -cmatch '^(\d+) tests?, \d+ benchmarks?$') { $counts.announced += [int]$Matches[1] }
        } elseif ($line -cmatch '^test result: \S+ (\d+) passed; (\d+) failed; (\d+) ignored; \d+ measured; (\d+) filtered out') {
            $found = $Matches
            . $close
            $open = $null
            $counts.passed += [int]$found[1]; $counts.failed += [int]$found[2]
            $counts.ignored += [int]$found[3]; $counts.filtered += [int]$found[4]
        } elseif ($line -cmatch '^test (.+?) \.\.\. (.*)$') {
            $name, $rest = $Matches[1], $Matches[2]
            . $close
            $open = $null
            $test = [pscustomobject]@{ Program = $program; Name = $name; Result = $rest; Reason = $null }
            if ($rest -cmatch '^ignored(?:, (.*))?$') { $test.Result = 'ignored'; $test.Reason = $Matches[1] }
            elseif ($rest -cnotin 'ok', 'FAILED') { $open = $test }
            $tests.Add($test)
            $last = $rest
        } elseif ($open -and $line -cin 'ok', 'FAILED') {
            $open.Result = $line
            $open = $null
        } elseif ($line) { $last = $line }
    }
    . $close
    foreach ($test in $tests) { $test.Name = ($test.Name -creplace ' - (should panic|compile fail|compile)\s*$').Replace('\', '/').TrimEnd() }
    return [pscustomobject]@{ Tests = $tests; Counts = $counts }
}

# Every difference from the expected list, by name. A test must appear exactly once in its program.
function Compare-SuiteTests([Collections.Generic.Dictionary[string, string]] $Names, $Run, [switch] $List) {
    $seen = [Collections.Generic.Dictionary[string, int]]::new([StringComparer]::Ordinal)
    foreach ($test in $Run.Tests) {
        $key = "$($test.Program)`t$($test.Name)"
        $shown = "$($test.Program) $($test.Name)"
        if (!$seen.TryAdd($key, 1)) { $seen[$key]++; continue }
        if (!$Names.ContainsKey($key)) { "extra: $shown" }
        elseif (!$List -and $test.Result -cne $Names[$key]) { "changed: $shown is $($test.Result), expected $($Names[$key])" }
    }
    foreach ($key in $seen.Keys) { if ($seen[$key] -gt 1) { "repeated: $($key.Replace("`t", ' ')) appears $($seen[$key]) times" } }
    foreach ($key in $Names.Keys) { if (!$seen.ContainsKey($key)) { "missing: $($key.Replace("`t", ' '))" } }
    # What the programs counted themselves must fit the names.
    if ($List) {
        # Wasmtime's host_segfault lists its tests without a total, so there can be more names than announced.
        if ($Run.Counts.announced -gt $Run.Tests.Count) { "results: $($Run.Tests.Count) tests listed but $($Run.Counts.announced) announced" }
        return
    }
    foreach ($pair in @('passed', 'ok'), @('failed', 'FAILED'), @('ignored', 'ignored')) {
        $named = @($Run.Tests | Where-Object Result -ceq $pair[1]).Count
        if ($Run.Counts[$pair[0]] -ne $named) { "results: $($Run.Counts[$pair[0]]) tests $($pair[0]) but $named named" }
    }
    if ($Run.Counts.filtered) { "results: $($Run.Counts.filtered) tests filtered out" }
}
# Size in bytes of each test program that Cargo named. Windows starts none of 2 GiB or more, which Rapier's can reach.
function Get-ProgramSizes([string] $Root, [string[]] $Lines) {
    $sizes = [ordered]@{}
    foreach ($line in $Lines) {
        if ($line -cnotmatch '^\s+Running .*\((.+-[0-9a-f]{16}(?:\.exe)?)\)\s*$') { continue }
        $file = [IO.FileInfo]::new([IO.Path]::Combine($Root, $Matches[1]))
        $sizes[$file.Name] = if ($file.Exists) { $file.Length } else { 'missing: not built' }
    }
    return $sizes
}
function Get-SizeFindings([Collections.IDictionary] $Sizes) {
    foreach ($name in $Sizes.Keys) {
        if ($Sizes[$name] -is [long] -and $Sizes[$name] -ge 2147483648) { "program: $name has $($Sizes[$name]) bytes, the limit is 2147483647" }
    }
}

# While a suite runs, its engine uses our tracked lock file. The one from before waits in $data/tmp/engine-lock,
# with a record that is complete before the engine's file changes. A killed run leaves the record behind.
function Enter-EngineLock([string] $Folder) {
    [void][IO.Directory]::CreateDirectory($Folder)
    try { return [IO.File]::Open("$Folder/in-use", [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None) }
    catch [IO.IOException] { throw 'Another engine suite is running in this checkout. Run one at a time.' }
}

# Returns what Restore-EngineLock does. A second record would replace the original, so an open one is settled first.
function Set-EngineLock([string] $Root, [string] $Folder, [hashtable] $Suite) {
    Restore-EngineLock $Root $Folder
    $target = Get-LockTarget $Suite
    $before = Get-FileState "$Root/$target"
    if ($before -cne 'none') { [IO.File]::Copy("$Root/$target", "$Folder/previous.lock", $true) }
    [IO.File]::Copy((Get-LockSource $Suite), "$Folder/next.lock", $true)
    [IO.File]::WriteAllLines("$Folder/record.txt", [string[]]($target, $Suite.Lock, $before, 'complete'))
    # A move replaces the file in one step, so a kill never leaves half of it.
    [IO.File]::Move("$Folder/next.lock", "$Root/$target", $true)
    if ((Get-FileState "$Root/$target") -cne $Suite.Lock) { throw "$target is not the lock file for this suite." }
}

# Puts the file from before back, or removes ours if there was none. Returns its path if there was a record.
function Restore-EngineLock([string] $Root, [string] $Folder) {
    $record = "$Folder/record.txt"
    if (!(Test-Path -LiteralPath $record)) { return }
    $target, $ours, $before, $end = [IO.File]::ReadAllLines($record)
    if ($end -ceq 'complete') {
        if ($target -cnotmatch '\Aengine(/[A-Za-z0-9_-]+)+/Cargo\.lock\z') { throw "$record names $target, which is no engine lock file." }
        $problem = Get-EngineFolderProblem $Root ($target -creplace '/Cargo\.lock\z')
        if ($problem) { throw "$record names $target, whose folder $problem." }
        $now = Get-FileState "$Root/$target"
        if ($now -cne $before) {
            $help = "The file from before the suite is $Folder/previous.lock. Put the right one in place, then delete $record."
            if ($now -cnotin $ours, 'none') { throw "Something else changed $target while a suite used it. $help" }
            if ($before -ceq 'none') { [IO.File]::Delete("$Root/$target") }
            else {
                [IO.File]::Copy("$Folder/previous.lock", "$Folder/next.lock", $true)
                if ((Get-FileState "$Folder/next.lock") -cne $before) { throw "$target cannot be put back. $help" }
                [IO.File]::Move("$Folder/next.lock", "$Root/$target", $true)
            }
        }
    }
    [IO.File]::Delete($record)
    [IO.File]::Delete("$Folder/previous.lock")
    return $target
}

function Get-LockNotice([string] $Target) {
    if ($Target) { "An earlier engine suite was killed before it could put $Target back. It is back as it was." }
}

# At the start, before the launcher notes the state of the checkout.
function Repair-EngineLock([string] $Root, [string] $Folder) {
    $guard = Enter-EngineLock $Folder
    try { $target = Restore-EngineLock $Root $Folder } finally { $guard.Dispose() }
    Get-LockNotice $target
}

# Cargo inside a Windows job, so the time limit ends every process it started. Returns the exit code.
# Uses the caller's $stage, $runPaths, $deadline and $Suite.
function Invoke-LimitedCargo {
    $log = "$($runPaths.logs)/$stage"
    # Cargo names each test program among its messages, so a run needs both streams in order. The graph needs Cargo's answer alone.
    $errors = if ($stage -ceq 'graph') { "$log-errors.log" } else { "$log.log" }
    $tree = [ProcessTree]::new([string[]](@("$rust/bin/cargo.exe") + $args), $root, "$log.log", $errors)
    try {
        while (!$tree.Wait(200)) {
            if ([DateTime]::UtcNow -lt $deadline) { continue }
            $tree.Stop()
            while ($tree.Running) { Start-Sleep -Milliseconds 50 }
            throw "The limit of $($Suite.Minutes) minutes passed during $stage. Every process it started was ended."
        }
        $tree.ExitCode
    } finally { $tree.Dispose() }
}

# Uses the launcher's run variables. Returns the result for its exit message.
function Invoke-EngineSuite([hashtable] $Suite, [switch] $List) {
    Add-Type -Path "$PSScriptRoot/../tests/ProcessTree.cs"
    $isTest = $Suite.Cargo[0] -ceq 'test'
    $runStage = if ($List) { 'list' } else { $Suite.Cargo[0] }
    $runPaths = Get-RunPaths $Suite.Subject
    $testAssetsPath = $runPaths.testing
    $settings = @(Get-SuiteSettings $root $Suite)
    $arguments = @(Get-SuiteArguments $root $Suite -List:$List)
    $receipt = New-RunReceipt $Suite.Subject (@('cargo') + $settings + $arguments)
    $receipt.launcherCommand = $launcherInvocation
    $receipt.limitMinutes = $Suite.Minutes
    $receipt.engineLockSha256 = $Suite.Lock
    $receipt.namesSha256 = $Suite.Names
    $receipt.listOnly = [bool]$List
    if ($repaired) { $receipt.repaired = $repaired }
    $receipt.build.role = 'engine suite, separate from the host and worker'
    $receipt.required = @('compiler', 'linker') + @(if ($isTest) { 'artifacts' })
    [void][IO.Directory]::CreateDirectory($runPaths.logs)
    $lockFolder = "$data/tmp/engine-lock"
    $guard = Enter-EngineLock $lockFolder
    $deadline = [DateTime]::UtcNow.AddMinutes($Suite.Minutes)
    try {
        $engines = @($Suite.Manifest) + @(if ($Suite.Patch) { (Get-PatchRows $root).Values }) | ForEach-Object { $_.Split('/')[0..1] -join '/' }
        $receipt.inputPaths = @(Get-BuildInputs; 'tools/engine', 'tools/tests/ProcessTree.cs'; $engines | Select-Object -Unique)
        $receipt.inputs = Get-InputHashes $root $receipt.inputPaths
        # Another start may have been killed since the repair at the start of this one.
        $notice = Get-LockNotice (Set-EngineLock $root $lockFolder $Suite)
        if ($notice) { Write-Host $notice; $receipt.repaired = $notice }
        Invoke-InWorkspace -TestAssets:$isTest -EngineSuite {
            Assert-RecordedCompiler
            if ($Suite.Wasi -and (Get-InstalledRustPins) -cne (Get-RustPins -EngineTests)) {
                throw 'This suite needs the WASI libraries. Run setup --engine-tests.'
            }
            $receipt.build.compiler = Get-ToolVersion "$rust/bin/rustc.exe" '--version'
            $receipt.build.linker = Get-ToolVersion "$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe" '-flavor', 'gnu', '--version'
            $stage = 'graph'
            $receipt.exitCode = Invoke-Cargo Invoke-LimitedCargo (Get-SuiteGraphArguments $root $Suite) -Settings $settings
            if ($receipt.exitCode) { throw "cargo tree failed with code $($receipt.exitCode). No test ran." }
            $findings = @(Get-SuiteGraphFindings $root ([IO.File]::ReadAllLines("$($runPaths.logs)/graph.log")) $Suite)
            if ($findings) { throw "$($findings -join "`n")`nNo test ran." }
            $stage = $runStage
            $receipt.exitCode = Invoke-Cargo Invoke-LimitedCargo $arguments -Settings $settings
        }
        # A list proves no test, so it never counts as a pass.
        $receipt.result = if ($receipt.exitCode) { 'fail' } elseif ($List) { 'listed' } else { 'pass' }
        if ($isTest) {
            $lines = [IO.File]::ReadAllLines("$($runPaths.logs)/$runStage.log")
            $names = Read-SuiteNames (Get-NamesPath $Suite.Name)
            $run = Read-SuiteTests $lines -List:$List
            $receipt.counts = [ordered]@{ expected = $names.Count; named = $run.Tests.Count } + $run.Counts
            $receipt.skipped = if ($List) { , @(@{ what = 'tests'; reason = '--list only names them' }) } else { @($run.Tests | Where-Object Result -ceq 'ignored' | ForEach-Object {
                    @{ what = "$($_.Program) $($_.Name)"; reason = $_.Reason ?? 'missing: Cargo printed no reason' } }) }
            $receipt.build.artifacts = Get-TestArtifacts $lines
            $receipt.programBytes = Get-ProgramSizes $root $lines
            Set-CaseResult $receipt @(Get-SizeFindings $receipt.programBytes; Compare-SuiteTests $names $run -List:$List)
            Write-Host "$($Suite.Subject): $(@($receipt.counts.Keys | ForEach-Object { "$($receipt.counts[$_]) $_" }) -join ', ')"
        } else {
            $receipt.skipped = @(@{ what = 'tests'; reason = 'this suite only builds' })
            $receipt.build.artifacts = 'missing: this suite builds a library, no program'
        }
    } catch [Management.Automation.PipelineStoppedException] {
        throw
    } catch {
        $receipt.exitCode = 1
        $receipt.result = 'fail'
        $receipt.error = $_.Exception.Message
        Write-Host $receipt.error
    } finally {
        try { [void](Restore-EngineLock $root $lockFolder) }
        catch {
            $receipt.exitCode = 1
            $receipt.result = 'fail'
            $receipt.error = @($receipt.error, $_.Exception.Message | Where-Object { $_ } | Select-Object -Unique) -join "`n"
            Write-Host $_.Exception.Message
        } finally { $guard.Dispose() }
        Write-RunReceipt $runPaths $receipt
    }
    return $receipt.result
}