#Requires -Version 7.2
# 0A checks. Dot-sourced by tools/wreckshop.ps1, which owns the run and its receipt.
# Expected values are written here or in world.txt, never read from the package.

$worldExpected = 'game/shared/world/tests/expected/world.txt'
$worldRequired = 'compiler', 'linker', 'artifacts'
$worldDependencies = 'bevy_app', 'bevy_ecs', 'bevy_tasks', 'bevy_transform'
# The hierarchy must run without rendering, assets, addons, storage or other engine parts.
$worldForbidden = '^(?:bevy_(?:render|window|winit|asset|scene|world_serialization|reflect|audio|replicon|rapier.*)|' +
    'wgpu.*|naga|winit|ash|serde|toml|wreckshop|wreckshop-worker|wasmtime.*|cranelift.*|' +
    'duckdb|libduckdb-sys|rusqlite|libsqlite3-sys|lightyear.*|rapier.*|steamworks.*)$'
$worldForbiddenModules = '^(?:vulkan-1|d3d11|d3d12|dxgi|opengl32|duckdb|steam_api64)\.dll$'

# Every file this result depends on. N3 reads the game's graph, which spans all engines.
function Get-WorldInputs {
    Get-BuildInputs
    'game/Cargo.toml', 'game/runtime/addon-worker/Cargo.toml', 'game/shared/world', 'engine'
    'tools/tests/world.ps1', 'tools/tests/expected.psd1'
}

function Invoke-WorldCargo([string[]] $CargoArgs) {
    $CargoArgs += '--locked'
    if ($Offline) { $CargoArgs += '--offline' }
    & "$PSScriptRoot/../cargo.ps1" @CargoArgs
    if ($LASTEXITCODE) { throw "cargo $($CargoArgs -join ' ') failed with code $LASTEXITCODE" }
}

# Runtime packages only. Build tools and procedural macros never reach the process.
function Get-RuntimePackages([string] $Package) {
    Invoke-WorldCargo @('tree', '-p', $Package, '-e', 'normal,no-proc-macro', '--prefix', 'none', '--format', '{p}') |
        ForEach-Object {
            if ($_ -cnotmatch '^(\S+) v(\S+)(?: \((?!\*)(.+?)\))?(?: \(\*\))?$') { throw "Unreadable cargo tree line: $_" }
            [pscustomobject]@{ Name = $Matches[1]; Version = $Matches[2]; Path = $Matches[3] }
        } | Sort-Object Name, Version -Unique
}

function Get-ForbiddenPackages([object[]] $Packages) {
    $Packages.Name | Where-Object { $_ -cmatch $worldForbidden } | Sort-Object -Unique
}

function Test-WorldGraph([object[]] $Packages) {
    $metadata = Invoke-WorldCargo @('metadata', '--no-deps', '--format-version', '1') | ConvertFrom-Json
    $declared = @(($metadata.packages | Where-Object name -ceq 'wreckshop-world').dependencies)
    if ((($declared.name | Sort-Object) -join ',') -cne ($worldDependencies -join ',')) {
        "direct dependencies are $($declared.name -join ', ')"
    }
    foreach ($dependency in $declared | Where-Object uses_default_features) {
        "$($dependency.name) enables default features"
    }
    foreach ($name in Get-ForbiddenPackages $Packages) { "forbidden package $name" }
    foreach ($package in $Packages | Where-Object Path) {
        $path = [IO.Path]::GetRelativePath($root, $package.Path).Replace('\', '/')
        if ($path -cne 'game/shared/world' -and !$path.StartsWith('engine/bevy/crates/')) {
            "path dependency $($package.Name) at $path"
        }
    }
    Get-ChildItem -LiteralPath "$root/game/shared/world" -Recurse -File |
        Select-String -CaseSensitive -Pattern '\b(?:sdk|addons|experiences)[\\/]' |
        ForEach-Object { "$($_.Filename):$($_.LineNumber) names a creator path" }
}

# Runs one probe. It prints its report and `ready`, then waits for its input to close.
function Invoke-Probe([string] $File, [string[]] $Arguments, [int] $Seconds = 30) {
    $start = [Diagnostics.ProcessStartInfo]::new($File)
    foreach ($argument in $Arguments) { $start.ArgumentList.Add($argument) }
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $probe = @{ Lines = @(); Problem = $null; Modules = @(); Children = @(); Window = $null }
    $process = [Diagnostics.Process]::Start($start)
    try {
        $errors = $process.StandardError.ReadToEndAsync()
        $clock = [Diagnostics.Stopwatch]::StartNew()
        while ($true) {
            $read = $process.StandardOutput.ReadLineAsync()
            $left = [math]::Max(0, $Seconds * 1000 - $clock.ElapsedMilliseconds)
            if (!$read.Wait([int]$left)) { $probe.Problem = 'timeout'; return $probe }
            if ($null -eq $read.Result) {
                $probe.Problem = "ended before ready: $($errors.Result.Trim())"
                return $probe
            }
            if ($read.Result -ceq 'ready') { break }
            $probe.Lines += $read.Result
        }

        $process.Refresh()
        $probe.Window = [long]$process.MainWindowHandle
        $probe.Modules = @($process.Modules.FileName)
        # Windows reuses process IDs, so an older process is not a child. Its own console
        # host is one, because CreateNoWindow gives the probe a hidden console.
        $probe.Children = @(Get-CimInstance Win32_Process -Filter "ParentProcessId = $($process.Id)" -ErrorAction Stop |
            Where-Object { $_.CreationDate -ge $process.StartTime -and
                $_.ExecutablePath -ne "$env:SystemRoot\System32\conhost.exe" } | ForEach-Object Name)

        $process.StandardInput.Close()
        $rest = $process.StandardOutput.ReadToEndAsync()
        if (!$process.WaitForExit(5000)) { $probe.Problem = 'did not stop within 5 seconds'; return $probe }
        $probe.Lines += @($rest.Result -split '\r?\n' | Where-Object { $_ })
        if ($process.ExitCode) { $probe.Problem = "exit code $($process.ExitCode): $($errors.Result.Trim())" }
        return $probe
    } finally {
        if (!$process.HasExited) {
            $process.Kill($true)
            if (!$process.WaitForExit(5000)) { $probe.Problem = 'could not be stopped' }
        }
        $process.Dispose()
    }
}

# The report ends where the probe's facts about this one run begin.
function Get-ProbeReport([string[]] $Lines) {
    foreach ($line in $Lines) {
        if ($line.StartsWith('completed ')) { return }
        $line
    }
}

function Get-FirstDifference([string[]] $Expected, [string[]] $Actual) {
    for ($index = 0; $index -lt [math]::Max($Expected.Count, $Actual.Count); $index++) {
        if ($Expected[$index] -cne $Actual[$index]) {
            return "line $($index + 1): expected '$($Expected[$index])', actual '$($Actual[$index])'"
        }
    }
}

function Test-ProbeRun([hashtable] $Probe, [string[]] $Expected, [int] $Workers, [string] $Completed) {
    if ($Probe.Problem) { return $Probe.Problem }
    $report = @(Get-ProbeReport $Probe.Lines)
    Get-FirstDifference $Expected $report
    Get-FirstDifference @(
        "completed $Completed"
        "workers compute $Workers jobs $Workers"
        "stopped $Workers of $Workers"
    ) @($Probe.Lines | Select-Object -Skip $report.Count)
}

function Test-ProbeProcess([string] $File, [hashtable] $Probe) {
    if ($Probe.Problem) { return $Probe.Problem }
    if (!$Probe.Modules) { 'no modules were read' }
    foreach ($module in $Probe.Modules) {
        if ((Split-Path -Leaf $module) -match $worldForbiddenModules -or
            ($module -ne $File -and !$module.StartsWith("$env:SystemRoot\", 'OrdinalIgnoreCase'))) {
            "unexpected module $module"
        }
    }
    if ($Probe.Window) { 'opened a window' }
    if ($Probe.Children) { "started $($Probe.Children -join ', ')" }
}

# Fills $Cases with an empty string for a pass or the reason for a failure.
# A step that throws leaves its cases out, and the caller reports them missing.
function Invoke-WorldCases([Collections.IDictionary] $Cases, [Collections.IDictionary] $Receipt,
    [string] $LogDirectory, [hashtable] $Inventory) {
    $record = { param($id, $problems)
        $Cases[$id] = @($problems | Where-Object { $_ }) -join '; '
        Write-Host $(if ($Cases[$id]) { "FAIL $id $($Cases[$id])" } else { "PASS $id" })
    }

    $packages = @(Get-RuntimePackages 'wreckshop-world')
    $Receipt.packages = @($packages | ForEach-Object { "$($_.Name) $($_.Version)" })
    & $record '0A-G1' (Test-WorldGraph $packages)
    $found = @(Get-ForbiddenPackages (Get-RuntimePackages 'wreckshop'))
    & $record '0A-N3' $('bevy_render', 'wgpu' | Where-Object { $_ -cnotin $found } | ForEach-Object { "accepted $_" })

    $log = "$LogDirectory/test.log"
    "cargo test -p wreckshop-world" | Set-Content -LiteralPath $log
    try { Invoke-WorldCargo @('test', '-p', 'wreckshop-world') 2>&1 | Tee-Object -FilePath $log -Append | Out-Host }
    finally {
        foreach ($line in Select-String -LiteralPath $log -CaseSensitive -Pattern '^test (?:\S+::)?w(\d\d)_\S+ \.\.\. (.+)$') {
            $id, $outcome = $line.Matches[0].Groups[1, 2].Value
            & $record "0A-W$id" $(if ($Cases.Contains("0A-W$id")) { 'ran twice' } elseif ($outcome -cne 'ok') { $outcome })
        }
    }

    # Names, counts and totals as Cargo printed them, for this package's two test binaries.
    $lines = @(Get-Content -LiteralPath $log)
    $own = @{ IgnoredTests = $Inventory.IgnoredTests; UnitTests = @{} }
    foreach ($binary in 'wreckshop_world', 'world') { $own.UnitTests[$binary] = $Inventory.UnitTests[$binary] }
    $tests = Compare-CargoTests $lines $own
    $Receipt.unitTests = $tests.Counts
    $Receipt.skipped = $tests.Skipped
    if ($tests.Problems) { throw ($tests.Problems -join "`n") }

    $file = [IO.Path]::GetFullPath("$data/build/debug/examples/world-probe.exe")
    $artifacts = Get-TestArtifacts $lines
    if ($artifacts -is [string]) { throw "build.artifacts $artifacts" }
    $artifacts['world-probe.exe'] = Get-ArtifactHash $file
    $Receipt.build.artifacts = $artifacts
    $expected = @(Get-Content -LiteralPath "$root/$worldExpected")
    $ascending = '101 102 103 104 105 106 107 108'
    $descending = '108 107 106 105 104 103 102 101'
    $runs = [ordered]@{}
    foreach ($run in @(
        @{ Id = '0A-P1'; Workers = 1; Order = 'ascending'; Completed = $ascending }
        @{ Id = '0A-P2'; Workers = 1; Order = 'descending'; Completed = $descending }
        @{ Id = '0A-P3'; Workers = 4; Order = 'ascending'; Completed = $ascending }
        @{ Id = '0A-P4'; Workers = 4; Order = 'descending'; Completed = $descending }
    )) {
        $probe = Invoke-Probe $file @("$($run.Workers)", $run.Order)
        $probe.Lines | Set-Content -LiteralPath "$LogDirectory/$($run.Id).log"
        & $record $run.Id (Test-ProbeRun $probe $expected $run.Workers $run.Completed)
        $runs[$run.Id] = $probe
    }
    $Receipt.modules = $runs['0A-P4'].Modules
    & $record '0A-M1' (Test-ProbeProcess $file $runs['0A-P4'])

    # Committing in completion order must be caught at the first move.
    $fault = Invoke-Probe $file @('4', 'descending', '--commit-as-completed')
    $difference = $fault.Problem ?? (Get-FirstDifference $expected @(Get-ProbeReport $fault.Lines))
    & $record '0A-N1' $(if ($difference -cne "line 32: expected 'event moved 101', actual 'event moved 108'") { "found $difference" })

    # A wrong expected value must be caught at the line that holds it.
    $wrong = @($expected)
    $wrong[11] = $wrong[11].Replace('world 2 3 0', 'world 2 4 0')
    $difference = Get-FirstDifference $wrong @(Get-ProbeReport $runs['0A-P1'].Lines)
    & $record '0A-N2' $(if ($difference -cne "line 12: expected '$($wrong[11])', actual '$($expected[11])'") { "found $difference" })

    # The probe announces the job step before it hangs, so an early stall cannot pass.
    $hung = Invoke-Probe $file @('4', 'ascending', '--hang') 5
    & $record '0A-N4' $(if ($hung.Problem -cne 'timeout' -or $hung.Lines[-1] -cne 'ordering') { "found $($hung.Problem)" })
}

# Counts the cases, writes the receipt and throws unless every expected case passed.
function Complete-WorldRun([hashtable] $Run, [Collections.IDictionary] $Receipt, [string[]] $Expected,
    [Collections.IDictionary] $Cases, [string[]] $Problems) {
    $Problems += @(Compare-Cases $Expected @($Cases.Keys))
    $Problems += @($Cases.Keys | Where-Object { $Cases[$_] } | ForEach-Object { "$_ $($Cases[$_])" })
    # Write-RunReceipt checks the build fields. Inputs are what 'stale' compares later.
    if (!$Receipt.inputPaths -or !$Receipt.inputs.Count) { $Problems += 'Receipt lacks a required field: inputs' }
    $passed = @($Cases.Values | Where-Object { !$_ }).Count
    $Receipt.cases = $Cases
    $Receipt.counts = @{
        expected = $Expected.Count; executed = $Cases.Count; passed = $passed; failed = $Cases.Count - $passed
    }
    $Receipt.exitCode = 0
    $Receipt.result = 'pass'
    Set-CaseResult $Receipt @($Problems | Where-Object { $_ })
    Write-RunReceipt $Run $Receipt
    if ($Receipt.result -ne 'pass') {
        throw "World $($Receipt.result). See .data/logs/$($Receipt.subject)/$($Receipt.run)."
    }
}

# Finishes a complete run, then the same run with one more expected case, then without
# each required field. Only the first may pass. The others must fail in their receipt
# and by throwing, which fails the command.
function Test-MissingCase([hashtable] $Run, [string[]] $Expected) {
    $cases = [ordered]@{}
    foreach ($id in $Expected) { $cases[$id] = '' }
    foreach ($control in @(
        @{ Name = 'complete'; Result = 'pass' }
        @{ Name = 'missing'; Extra = '0A-EXTRA'; Result = 'fail'; Error = 'results: missing case 0A-EXTRA' }
        @{ Name = 'compiler'; Result = 'fail'; Error = 'Receipt lacks a required field: build.compiler' }
        @{ Name = 'linker'; Result = 'fail'; Error = 'Receipt lacks a required field: build.linker' }
        @{ Name = 'artifacts'; Result = 'fail'; Error = 'Receipt lacks a required field: build.artifacts' }
        @{ Name = 'inputs'; Result = 'fail'; Error = 'Receipt lacks a required field: inputs' }
    )) {
        $paths = $Run.Clone()
        $paths.validation = "$($Run.testing)/n5-$($control.Name)"
        $receipt = New-RunReceipt 'game/platform/world' $launcherInvocation
        $receipt.required = $worldRequired
        $receipt.build.compiler = $receipt.build.linker = 'stand-in'
        $receipt.build.artifacts = @{ standIn = 'stand-in' }
        $receipt.inputPaths = @('stand-in')
        $receipt.inputs = @{ standIn = 'stand-in' }
        switch ($control.Name) {
            { $_ -in 'compiler', 'linker' } { $receipt.build[$_] = 'missing: control' }
            'artifacts' { $receipt.build.artifacts = @{ standIn = 'missing: control' } }
            'inputs' { $receipt.inputs = @{} }
        }
        $threw = $false
        try {
            Complete-WorldRun $paths $receipt @($Expected; if ($control.Extra) { $control.Extra }) $cases @() 6>$null
        } catch { $threw = $true }
        $saved = Get-Content -LiteralPath "$($paths.validation)/result.json" -Raw | ConvertFrom-Json -AsHashtable
        $fails = $control.Result -ne 'pass'
        if ($saved.result -cne $control.Result -or $saved.error -cne $control.Error -or
            $saved.exitCode -ne [int]$fails -or $threw -ne $fails) {
            "$($control.Name) run: $($saved.result), exit code $($saved.exitCode), threw $threw, $($saved.error)"
        }
    }
}

function Invoke-WorldCheck([hashtable] $Inventory) {
    $run = Get-RunPaths 'game/platform/world'
    $receipt = New-RunReceipt 'game/platform/world' $launcherInvocation
    $receipt.required = $worldRequired
    $receipt.build.role = 'object world library and its probe'
    [void][IO.Directory]::CreateDirectory($run.logs)
    # cargo.ps1 reads this, so test files stay with this run.
    $testAssetsPath = $run.testing
    $expected = @(($Inventory.Suites | Where-Object Id -ceq 'world').Cases)
    $cases = [ordered]@{}
    $problems = @()
    try {
        try {
            $receipt.inputPaths = @(Get-WorldInputs)
            $receipt.inputs = Get-InputHashes $root $receipt.inputPaths
            $receipt.build.compiler = Get-ToolVersion "$rust/bin/rustc.exe" '--version'
            $receipt.build.linker = Get-ToolVersion "$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe" '-flavor', 'gnu', '--version'
            Invoke-WorldCases $cases $receipt $run.logs $Inventory
            $cases['0A-N5'] = @(Test-MissingCase $run $expected) -join '; '
        } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] { throw }
        catch { $problems += $_.Exception.Message }
        Complete-WorldRun $run $receipt $expected $cases $problems
    } finally {
        if ($receipt.result -eq 'interrupted') { Write-RunReceipt $run $receipt }
    }
}
