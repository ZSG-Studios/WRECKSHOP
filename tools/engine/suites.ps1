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

# The tracked lock file for a suite, the lock file Cargo reads, and the hash of either.
function Get-LockSource([hashtable] $Suite) { "$PSScriptRoot/locks/$($Suite.Manifest -creplace '\Aengine/' -creplace 'toml\z', 'lock')" }
function Get-LockTarget([hashtable] $Suite) { $Suite.Manifest -creplace 'toml\z', 'lock' }
function Get-LockHash([string] $Path) {
    if (Test-Path -LiteralPath $Path -PathType Leaf) { (Get-FileHash -LiteralPath $Path).Hash } else { 'none' }
}

# Everything wrong with the table. Each line names its entry.
function Get-SuiteFindings([string] $Root, [hashtable] $Suites) {
    $keys = 'Subject', 'Manifest', 'Lock', 'Cargo', 'Test', 'Patch', 'Debug', 'Wasi', 'Minutes', 'Listed', 'Ignored'
    foreach ($name in $Suites.Keys | Sort-Object) {
        $suite = $Suites[$name]
        foreach ($key in $suite.Keys) { if ($key -cnotin $keys) { "suite ${name}: unknown key $key" } }
        foreach ($key in $keys) { if ($key -cnotin $suite.Keys) { "suite ${name}: missing key $key" } }
        if ($suite.Subject -cnotmatch '\Aengine/[a-z0-9_]+/[a-z0-9-]+\z') { "suite ${name}: subject $($suite.Subject)" }
        foreach ($key in 'Patch', 'Debug', 'Wasi') { if ($suite[$key] -isnot [bool]) { "suite ${name}: $key must be true or false" } }
        if ($suite.Minutes -isnot [int] -or $suite.Minutes -lt 1) { "suite ${name}: Minutes must be a positive number" }
        foreach ($key in 'Listed', 'Ignored') { if ($suite[$key] -isnot [int] -or $suite[$key] -lt 0) { "suite ${name}: $key must be a number" } }
        $folder = "$($suite.Manifest)" -creplace '/Cargo\.toml\z', ''
        $problem = if ($folder -ceq $suite.Manifest) { 'does not name a Cargo.toml' } else { Get-EngineFolderProblem $Root $folder }
        if ($problem) { "suite ${name}: manifest $($suite.Manifest) $problem" }
        elseif ((Get-LockHash (Get-LockSource $suite)) -cne $suite.Lock) { "suite ${name}: its file in tools/engine/locks is not the one with this hash" }
        $command, $rest = @($suite.Cargo)
        if ($command -cnotin 'test', 'build') { "suite ${name}: command $command" }
        # The graph check must see the same packages and features, so it has to know every argument.
        for ($index = 0; $index -lt $rest.Count; $index++) {
            if ($rest[$index] -cin '-p', '--features', '--test') { $index++ }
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

# Counts, skipped cases and problems from the output of a test run or of --list.
function Read-SuiteTests([hashtable] $Suite, [string[]] $Lines, [switch] $List) {
    $counts = [ordered]@{ listed = 0; passed = 0; failed = 0; ignored = 0; filtered = 0 }
    $skipped = @()
    $announced = 0
    foreach ($line in $Lines) {
        if ($List) {
            if ($line -cmatch ': test$') { $counts.listed++ }
            elseif ($line -cmatch '^(\d+) tests?, \d+ benchmarks?$') { $announced += [int]$Matches[1] }
        } elseif ($line -cmatch '^test result: \S+ (\d+) passed; (\d+) failed; (\d+) ignored; \d+ measured; (\d+) filtered out') {
            $counts.passed += [int]$Matches[1]; $counts.failed += [int]$Matches[2]
            $counts.ignored += [int]$Matches[3]; $counts.filtered += [int]$Matches[4]
        } elseif ($line -cmatch '^test (.+?) \.\.\. ignored(?:, (.*))?$') {
            $skipped += @{ what = $Matches[1]; reason = $Matches[2] ?? 'missing: Cargo printed no reason' }
        }
    }
    $problems = @(
        if ($List) {
            # Wasmtime's host_segfault lists its tests without a total, so there can be more names than announced.
            if ($announced -gt $counts.listed) { "results: $($counts.listed) tests listed but $announced announced" }
        } else {
            $counts.listed = $counts.passed + $counts.failed + $counts.ignored
            if ($counts.failed) { "results: $($counts.failed) tests failed" }
            if ($counts.filtered) { "results: $($counts.filtered) tests filtered out" }
            if ($skipped.Count -ne $counts.ignored) { "results: $($counts.ignored) tests ignored but $($skipped.Count) named" }
            if ($counts.ignored -ne $Suite.Ignored) { "results: $($counts.ignored) tests ignored, expected $($Suite.Ignored)" }
        }
        if (!$counts.listed) { 'results: Cargo reported no test' }
        elseif ($counts.listed -ne $Suite.Listed) { "results: $($counts.listed) tests, expected $($Suite.Listed)" }
    )
    return [pscustomobject]@{ Counts = $counts; Skipped = $skipped; Problems = $problems }
}

# While a suite runs, its engine uses our tracked lock file. The one from before waits in $data/tmp/engine-lock,
# with a record that is complete before the engine's file changes. A killed run leaves the record behind.
function Enter-EngineLock([string] $Folder) {
    [void][IO.Directory]::CreateDirectory($Folder)
    try { return [IO.File]::Open("$Folder/in-use", [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None) }
    catch [IO.IOException] { throw 'Another engine suite is running in this checkout. Run one at a time.' }
}

function Set-EngineLock([string] $Root, [string] $Folder, [hashtable] $Suite) {
    $target = Get-LockTarget $Suite
    $before = Get-LockHash "$Root/$target"
    if ($before -cne 'none') { [IO.File]::Copy("$Root/$target", "$Folder/previous.lock", $true) }
    [IO.File]::Copy((Get-LockSource $Suite), "$Folder/next.lock", $true)
    [IO.File]::WriteAllLines("$Folder/record.txt", [string[]]($target, $Suite.Lock, $before, 'complete'))
    # A move replaces the file in one step, so a kill never leaves half of it.
    [IO.File]::Move("$Folder/next.lock", "$Root/$target", $true)
    if ((Get-LockHash "$Root/$target") -cne $Suite.Lock) { throw "$target is not the lock file for this suite." }
}

# Puts the file from before back, or removes ours if there was none. Returns its path if there was a record.
function Restore-EngineLock([string] $Root, [string] $Folder) {
    $record = "$Folder/record.txt"
    if (!(Test-Path -LiteralPath $record)) { return }
    $target, $ours, $before, $end = [IO.File]::ReadAllLines($record)
    if ($end -ceq 'complete') {
        if ($target -cnotmatch '\Aengine(/[A-Za-z0-9_-]+)+/Cargo\.lock\z') { throw "$record names $target, which is no engine lock file." }
        $now = Get-LockHash "$Root/$target"
        if ($now -cne $before) {
            $help = "The file from before the suite is $Folder/previous.lock. Put the right one in place, then delete $record."
            if ($now -cnotin $ours, 'none') { throw "Something else changed $target while a suite used it. $help" }
            if ($before -ceq 'none') { [IO.File]::Delete("$Root/$target") }
            else {
                [IO.File]::Copy("$Folder/previous.lock", "$Folder/next.lock", $true)
                if ((Get-LockHash "$Folder/next.lock") -cne $before) { throw "$target cannot be put back. $help" }
                [IO.File]::Move("$Folder/next.lock", "$Root/$target", $true)
            }
        }
    }
    [IO.File]::Delete($record)
    [IO.File]::Delete("$Folder/previous.lock")
    return $target
}

# At the start, before the launcher notes the state of the checkout.
function Repair-EngineLock([string] $Root, [string] $Folder) {
    $guard = Enter-EngineLock $Folder
    try { $target = Restore-EngineLock $Root $Folder } finally { $guard.Dispose() }
    if ($target) { "An earlier engine suite was killed before it could put $target back. It is back as it was." }
}

# Cargo inside a Windows job, so the time limit ends every process it started. Returns the exit code.
# Uses the caller's $stage, $runPaths, $deadline and $Suite.
function Invoke-LimitedCargo {
    $log = "$($runPaths.logs)/$stage"
    $tree = [ProcessTree]::new([string[]](@("$rust/bin/cargo.exe") + $args), $root, "$log.log", "$log-errors.log")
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
        Set-EngineLock $root $lockFolder $Suite
        Invoke-InWorkspace -TestAssets:$isTest -NoNetwork {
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
        $receipt.result = if ($receipt.exitCode -eq 0) { 'pass' } else { 'fail' }
        if ($isTest) {
            $tests = Read-SuiteTests $Suite ([IO.File]::ReadAllLines("$($runPaths.logs)/$runStage.log")) -List:$List
            $receipt.counts = $tests.Counts
            $receipt.skipped = $tests.Skipped
            $receipt.build.artifacts = Get-TestArtifacts ([IO.File]::ReadAllLines("$($runPaths.logs)/$runStage-errors.log"))
            Set-CaseResult $receipt $tests.Problems
            Write-Host "$($Suite.Subject): $(@($tests.Counts.Keys | ForEach-Object { "$($tests.Counts[$_]) $_" }) -join ', ')"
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
            $receipt.error = @($receipt.error, $_.Exception.Message | Where-Object { $_ }) -join "`n"
            Write-Host $_.Exception.Message
        } finally { $guard.Dispose() }
        Write-RunReceipt $runPaths $receipt
    }
    return $receipt.result
}