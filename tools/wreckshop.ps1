#Requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('setup','doctor','list','build','test','addons','check','check-addon','website','layout','startup')]
    [string] $Command = 'list',
    [Parameter(Position = 1)]
    [string] $Addon,
    [string[]] $Language,
    [switch] $Offline,
    [switch] $Rebuild,
    [switch] $Steam,
    [ValidateRange(1,2147483647)]
    [int] $KeepRuns = 5,
    [ValidateLength(1,40)]
    [ValidatePattern('(?-i:\A[a-z0-9]+(?:-[a-z0-9]+)*\z)')]
    [string] $RunLabel
)

$ErrorActionPreference = 'Stop'
if ($Command -in 'setup','doctor','list' -and
    ($PSBoundParameters.ContainsKey('KeepRuns') -or $PSBoundParameters.ContainsKey('RunLabel'))) {
    throw '-KeepRuns and -RunLabel apply to build, test, addons, check, check-addon, website, layout or startup.'
}
$launcherInvocation = @('tools/wreckshop.ps1', $Command)
if ($Steam) {
    if ($Command -notin 'build','test') { throw '-Steam applies to build or test.' }
    $launcherInvocation += '-Steam'
}
if ($Addon) { $launcherInvocation += $Addon }
if ($Language) { $launcherInvocation += @('-Language') + $Language }
if ($Offline) { $launcherInvocation += '-Offline' }
if ($Rebuild) { $launcherInvocation += '-Rebuild' }
if ($PSBoundParameters.ContainsKey('KeepRuns')) { $launcherInvocation += @('-KeepRuns', "$KeepRuns") }
if ($RunLabel) { $launcherInvocation += @('-RunLabel', $RunLabel) }
. "$PSScriptRoot/discovery.ps1"
$inventory = Get-Inventory
$addonPackages = @($inventory.Packages | Where-Object State -eq 'current')
if ($Command -eq 'check-addon') {
    if ($Language -or !$Addon) { throw 'Use check-addon <addon-id> without -Language.' }
    $addonPackages = @($addonPackages | Where-Object Id -ceq $Addon)
    if ($addonPackages.Count -ne 1) { throw "unknown addon $Addon" }
    $Language = $addonPackages[0].Language
    $Command = 'check'
} elseif ($Command -eq 'startup') {
    $experience = @($inventory.Experiences | Where-Object { $_.Id -ceq $Addon -and $_.State -eq 'current' -and $_.Suite -ceq 'startup' })
    if ($experience.Count -ne 1) { throw "Use startup <experience-id>. No startup suite for '$Addon'." }
} elseif ($Addon) { throw 'A package ID applies only to check-addon or startup.' }
if ($Language -and $Command -notin 'list','addons','check') { throw '-Language applies to list, addons or check.' }
if ($Rebuild -and $Command -notin 'addons','check') { throw '-Rebuild applies to addons or check.' }
if ($Command -eq 'setup') {
    & "$PSScriptRoot/windows/setup.ps1" -Offline:$Offline
    return
}
. "$PSScriptRoot/workspace.ps1"
$targets = (Import-PowerShellDataFile "$PSScriptRoot/addons/catalog.psd1").Targets
if ($Language) {
    $selected = @{}
    foreach ($requested in ($Language -split ',' | ForEach-Object { $_.Trim() } | Select-Object -Unique)) {
        $match = $targets | Where-Object {
            if ($Addon) { $requested -eq $_.Id } else { $requested -in $_.Id,$_.Name,$_.Alias }
        }
        if (!$match) { throw "Unknown language '$requested'. Run tools/wreckshop.ps1 list." }
        $selected[$match.Id] = $true
    }
    $targets = @($targets | Where-Object { $selected.ContainsKey($_.Id) })
}
if ($Command -eq 'list') {
    $targets | ForEach-Object { [pscustomobject]$_ } | Select-Object Id,Name,Tool,Profile
    return
}
if ($Command -eq 'doctor') {
    Invoke-InWorkspace {
        foreach ($name in $packages.Keys) {
            $path = Join-Path $paths[$name] $packages[$name].Probe
            if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing $name. Run setup." }
        }
        foreach ($file in 'bin/rustc.exe','bin/cargo.exe','bin/rustfmt.exe','lib/rustlib/wasm32-unknown-unknown/lib/libcore-*.rlib') {
            if (!(Test-Path -Path "$rust/$file")) { throw "Missing Rust component $file. Run setup." }
        }
        foreach ($tool in 'dlltool','zig-cc','zig-cxx','zig-ar') {
            if (!(Test-Path -LiteralPath "$data/tools/bin/$tool.exe")) { throw "Missing $tool. Run setup." }
        }
        Invoke-Compiler "$rust/bin/rustc.exe" --version
        Invoke-Compiler "$rust/bin/cargo.exe" --version
        Invoke-Compiler "$($paths.wasi)/bin/clang.exe" --version
        Write-Host 'Zig ' -NoNewline
        Invoke-Compiler "$($paths.zig)/zig.exe" version
        Invoke-Compiler "$($paths.odin)/odin.exe" version
        Invoke-Compiler "$($paths.c3)/c3c.exe" --version
        Write-Host '.NET ' -NoNewline
        Invoke-Compiler "$($paths.dotnet)/dotnet.exe" --version
        Write-Host 'Node ' -NoNewline
        Invoke-Compiler "$($paths.node)/node.exe" --version
        Write-Host 'AssemblyScript ' -NoNewline
        Invoke-Compiler "$($paths.node)/node.exe" "$($paths.asc)/bin/asc.js" --version
        Write-Host 'TypeScript ' -NoNewline
        Invoke-Compiler "$($paths.ts)/lib/tsc.exe" --version
        Write-Host "QuickJS $((Get-Content -LiteralPath "$($paths.quickjs)/VERSION" -Raw).Trim())"
        Write-Host "Luau $($packages.luau.Directory.Split('/')[1]) compiler and VM sources"
    }
    return
}

function Invoke-CargoRun([string] $Subject, [string[]] $CargoArgs) {
    $cargoArgs += '--locked'
    if ($Offline) { $cargoArgs += '--offline' }
    $runPaths = Get-RunPaths $Subject
    $receipt = New-RunReceipt $Subject (@('tools/cargo.ps1') + $cargoArgs)
    $receipt.launcherCommand = $launcherInvocation
    $receipt.cargoLockSha256 = (Get-FileHash -LiteralPath "$root/Cargo.lock").Hash
    $receipt.workspaceManifestSha256 = (Get-FileHash -LiteralPath "$root/Cargo.toml").Hash
    $testAssetsPath = $runPaths.testing
    $log = "$($runPaths.logs)/$($cargoArgs[0]).log"
    [void][IO.Directory]::CreateDirectory($runPaths.logs)
    "cargo $($cargoArgs -join ' ')" | Set-Content -LiteralPath $log
    try {
        & "$PSScriptRoot/cargo.ps1" @cargoArgs 2>&1 | Tee-Object -FilePath $log -Append | Out-Host
        $receipt.exitCode = $LASTEXITCODE
        $receipt.result = if ($receipt.exitCode -eq 0) { 'pass' } else { 'fail' }
    } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] {
        throw
    } catch {
        $receipt.exitCode = 1
        $receipt.result = 'fail'
        $receipt.error = $_.Exception.Message
        $receipt.error | Tee-Object -FilePath $log -Append | Out-Host
    } finally {
        if ($cargoArgs[0] -eq 'test') {
            $counts = @{ passed = 0; failed = 0; ignored = 0; filtered = 0 }
            $summaries = Select-String -LiteralPath $log -Pattern 'test result: .*? (\d+) passed; (\d+) failed; (\d+) ignored; (?:\d+ measured; )?(\d+) filtered out'
            foreach ($summary in $summaries) {
                $groups = $summary.Matches[0].Groups
                $counts.passed += [int]$groups[1].Value
                $counts.failed += [int]$groups[2].Value
                $counts.ignored += [int]$groups[3].Value
                $counts.filtered += [int]$groups[4].Value
            }
            if ($summaries) { $receipt.counts = $counts }
            if ($receipt.result -eq 'pass') {
                $executed = @(Select-String -LiteralPath $log -CaseSensitive -Pattern '^test (\S+) \.\.\. ok$' |
                    ForEach-Object { $_.Matches[0].Groups[1].Value })
                Set-CaseResult $receipt @(Compare-Cases $inventory.UnitTests $executed)
                if ($receipt.result -eq 'pass') { Set-CaseResult $receipt @(Compare-Catalog) }
            }
        } else {
            $receipt.skipped = @('tests')
        }
        Write-RunReceipt $runPaths $receipt
    }
    return $receipt.result
}

function Set-CaseResult($Receipt, [string[]] $Problems) {
    if (!$Problems) { return }
    $Receipt.result = 'fail'
    $Receipt.exitCode = 1
    $Receipt.error = $Problems -join "`n"
    Write-Host $Receipt.error
}

# The offline catalog must print exactly the frozen lines.
function Compare-Catalog {
    $cargo = @('run', '--quiet', '--locked', '-p', 'wreckshop')
    if ($Offline) { $cargo += '--offline' }
    $lines = @(& "$PSScriptRoot/cargo.ps1" @cargo -- --catalog)
    if ($LASTEXITCODE -or ($lines -join "`n") -cne ($inventory.Catalog -join "`n")) {
        return "results: --catalog differs: $($lines -join ', ')"
    }
}

function Invoke-LauncherRetention {
    try {
        . "$PSScriptRoot/retention.ps1"
        Invoke-RunRetention -DataRoot $data -Subjects $subjects -Keep $KeepRuns -CurrentRun $runId | Out-Host
    } catch [Management.Automation.PipelineStoppedException] {
        throw
    } catch {
        Write-Warning "Run retention could not finish: $($_.Exception.Message)" -WarningAction Continue
    }
}

$startedAt = [DateTime]::UtcNow
$isAddonRun = $Command -in 'addons','check'
if ($isAddonRun -and !$IsWindows) { throw 'The addon toolchain currently targets Windows x64.' }
$subjects = if ($isAddonRun) {
    'workspace/addons'
    if ($Command -eq 'check') { 'game/runtime/addon-worker/build' }
    foreach ($addonPackage in $addonPackages) { $addonPackage.Path }
} elseif ($Command -eq 'website') { 'website/build' }
elseif ($Command -eq 'layout') { 'workspace/discovery' }
elseif ($Command -eq 'startup') { "$($experience[0].Path)/startup" }
else { "workspace/$Command" }
if ($isAddonRun) {
    $addonPackages = @($addonPackages | Where-Object { $_.Language -in $targets.Id })
}
$runId = New-RunId $startedAt $subjects -Label $RunLabel
$sourceIdentity = [ordered]@{
    commit = git -C $root rev-parse HEAD
    dirty = [bool](git --no-optional-locks -C $root status --porcelain | Select-Object -First 1)
    diffSha256 = Get-DiffIdentity $root
    hostOs = [Runtime.InteropServices.RuntimeInformation]::OSDescription
    target = $pin.Target
    features = if ($Steam) { 'default,steam' } else { 'default' }
    freeBytesBefore = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($root)).AvailableFreeSpace
    rustPinSha256 = (Get-FileHash -LiteralPath "$PSScriptRoot/windows/rust.psd1").Hash
    toolPinsSha256 = (Get-FileHash -LiteralPath "$PSScriptRoot/windows/packages.psd1").Hash
}
Write-Host "WRECKSHOP $Command run $runId"

if ($Command -eq 'layout') {
    $paths = Get-RunPaths 'workspace/discovery'
    $receipt = New-RunReceipt 'workspace/discovery' $launcherInvocation
    [void][IO.Directory]::CreateDirectory($paths.logs)
    $log = "$($paths.logs)/validation.log"
    $expected = @(($inventory.Suites | Where-Object Id -ceq 'discovery').Cases)
    $executed = @()
    try {
        & "$PSScriptRoot/tests/layout.ps1" *>&1 | Tee-Object -FilePath $log | Out-Host
        & "$PSScriptRoot/tests/discovery.ps1" *>&1 | Tee-Object -FilePath $log -Append | Out-Host
        $executed = @(Select-String -LiteralPath $log -CaseSensitive -Pattern '^(?:PASS|FAIL) (\S+)$' |
            ForEach-Object { $_.Matches[0].Value.Split(' ')[1] })
        $passed = @(Select-String -LiteralPath $log -CaseSensitive -Pattern '^PASS (\S+)$')
        $receipt.counts = @{ expected = $expected.Count; executed = $executed.Count; passed = $passed.Count
            failed = $executed.Count - $passed.Count; skipped = 0 }
        $receipt.result = 'pass'
        $receipt.exitCode = 0
        $problems = @(Compare-Cases $expected $executed)
        if ($passed.Count -ne $executed.Count) { $problems += 'results: a discovery control failed' }
        Set-CaseResult $receipt $problems
    } catch {
        $receipt.result = 'fail'
        $receipt.exitCode = 1
        $receipt.error = $_.Exception.Message
        $receipt.error | Tee-Object -FilePath $log -Append | Out-Host
    } finally { Write-RunReceipt $paths $receipt }
    Invoke-LauncherRetention
    if ($receipt.result -ne 'pass') { throw "Layout $($receipt.result). See .data/logs/workspace/discovery/$runId." }
    return
}

if ($Command -eq 'startup') {
    $startupPaths = Get-RunPaths $subjects
    $receipt = New-RunReceipt $subjects $launcherInvocation
    $suite = $inventory.Suites | Where-Object Id -ceq 'startup'
    $expected = @($suite.Pass) + @($suite.Refused) + @($suite.Control)
    [void][IO.Directory]::CreateDirectory($startupPaths.logs)
    $buildLog = "$($startupPaths.logs)/build.log"
    $testLog = "$($startupPaths.logs)/test.log"
    $cargoFlags = @('--locked', '-p', 'wreckshop')
    if ($Offline) { $cargoFlags += '--offline' }
    try {
        $declared = (Read-Manifest $root "$($experience[0].Path)/tests/validation.toml").suite
        if ($declared -cne 'startup') { throw "inventory: unknown suite $declared in $($experience[0].Path)" }
        & "$PSScriptRoot/cargo.ps1" build @cargoFlags 2>&1 | Tee-Object -FilePath $buildLog | Out-Host
        if ($LASTEXITCODE) { throw "Cargo build failed with code $LASTEXITCODE" }
        # The platform must not contain a guest runtime. Only the worker may.
        $graph = @(& "$PSScriptRoot/cargo.ps1" tree @cargoFlags --prefix none --edges normal)
        if ($LASTEXITCODE -or !($graph -cmatch '^wreckshop v')) { throw 'Cargo could not list the dependencies.' }
        if ($graph -cmatch '^wasmtime') { throw 'The platform links wasmtime.' }
        $program = "$data/build/debug/wreckshop.exe"
        $receipt.programSha256 = (Get-FileHash -LiteralPath $program).Hash
        $receipt.inputs = Get-InputHashes $root 'Cargo.toml', 'Cargo.lock', 'game', 'experiences', 'addons', 'tools/tests/startup.ps1', 'tools/tests/expected.psd1'
        & "$PSScriptRoot/tests/startup.ps1" -Program $program -Work $startupPaths.testing *>&1 |
            Tee-Object -FilePath $testLog | Out-Host
        $receipt.result = 'pass'
        $receipt.exitCode = 0
    } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] {
        throw
    } catch {
        $receipt.result = 'fail'
        $receipt.exitCode = 1
        $receipt.error = $_.Exception.Message
        $receipt.error | Tee-Object -FilePath $testLog -Append | Out-Host
    } finally {
        if (Test-Path -LiteralPath $testLog) {
            $executed = @(Select-String -LiteralPath $testLog -CaseSensitive -Pattern '^(PASS|FAIL) (\S+)$')
            $passed = @($executed | Where-Object { $_.Matches[0].Groups[1].Value -ceq 'PASS' })
            $receipt.counts = @{ expected = $expected.Count; executed = $executed.Count; passed = $passed.Count
                failed = $executed.Count - $passed.Count; skipped = 0 }
            if ($receipt.result -eq 'pass') {
                Set-CaseResult $receipt @(Compare-Cases $expected @($passed | ForEach-Object { $_.Matches[0].Groups[2].Value }))
            }
        }
        Write-RunReceipt $startupPaths $receipt
    }
    Invoke-LauncherRetention
    if ($receipt.result -ne 'pass') { throw "Startup $($receipt.result). See .data/logs/$subjects/$runId." }
    return
}

if ($Command -eq 'website') {
    . "$PSScriptRoot/website/build.ps1"
    try { Invoke-InWorkspace { Build-Website } }
    finally { Invoke-LauncherRetention }
    return
}

if (!$isAddonRun) {
    $workspaceArgs = @($Command, '--workspace')
    if ($Steam) { $workspaceArgs += @('--features', 'wreckshop/steam') }
    $workspaceResult = Invoke-CargoRun "workspace/$Command" $workspaceArgs
    if ($workspaceResult -in 'pass','fail') { Invoke-LauncherRetention }
    if ($workspaceResult -ne 'pass') {
        throw "Cargo $Command $workspaceResult. See .data/logs/workspace/$Command/$runId."
    }
    return
}

$matrixPaths = Get-RunPaths 'workspace/addons'
$matrix = New-RunReceipt 'workspace/addons' $launcherInvocation
$matrix.children = @()
try {
    $blockedBy = $null
    if ($Command -eq 'check') {
        $workerPaths = Get-RunPaths 'game/runtime/addon-worker/build'
        $workerReceipt = "$($workerPaths.validation)/result.json"
        $matrix.worker = Get-RunRelativePath $matrixPaths.validation $workerReceipt
        $workerResult = Invoke-CargoRun 'game/runtime/addon-worker/build' @('build', '-p', 'wreckshop-worker')
        if ($workerResult -eq 'interrupted') { throw [OperationCanceledException]::new('Worker build interrupted.') }
        if ($workerResult -ne 'pass') {
            $blockedBy = $workerReceipt
        }
    }
    . "$PSScriptRoot/addons/build.ps1"
    $matrix.children = @(Invoke-InWorkspace {
        Build-Addons -Packages $addonPackages -Targets $targets -Inventory $inventory `
            -Verify:($Command -eq 'check') -Rebuild:$Rebuild -BlockedBy $blockedBy
    })
    $matrix.counts = @{
        expected = $addonPackages.Count
        selected = $addonPackages.Count
        passed = @($matrix.children | Where-Object result -eq 'pass').Count
        failed = @($matrix.children | Where-Object result -eq 'fail').Count
        blocked = @($matrix.children | Where-Object result -eq 'blocked').Count
    }
    $interrupted = $matrix.children | Where-Object result -eq 'interrupted' | Select-Object -First 1
    if ($interrupted) { $matrix.result = 'interrupted' }
    elseif ($blockedBy) { $matrix.result = 'blocked' }
    elseif ($matrix.counts.passed -eq $addonPackages.Count) { $matrix.result = 'pass' }
    else { $matrix.result = 'fail' }
    $matrix.exitCode = if ($matrix.result -eq 'pass') { 0 } else { 1 }
    if ($matrix.result -eq 'pass') {
        Set-CaseResult $matrix @(Compare-Cases @($addonPackages.Id) @($matrix.children | ForEach-Object { $_.addon }))
    }
} catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] {
    throw
} catch {
    $matrix.result = 'fail'
    $matrix.exitCode = 1
    $matrix.error = $_.Exception.Message
    throw
} finally {
    Write-RunReceipt $matrixPaths $matrix
}
if ($matrix.result -in 'pass','fail','blocked' -and $matrix.children.Count -eq $addonPackages.Count) {
    Invoke-LauncherRetention
}
if ($matrix.exitCode) {
    throw "Addon $Command $($matrix.result). See .data/validation/workspace/addons/$runId/result.json."
}
$verb = if ($Command -eq 'check') { 'Verified' } else { 'Built' }
Write-Host "$verb $($addonPackages.Count) addon(s) in .data/exports/addons."
