#Requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('setup','doctor','list','build','test','addons','check','check-addon','website')]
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
    throw '-KeepRuns and -RunLabel apply to build, test, addons, check or check-addon.'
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
if ($Command -eq 'check-addon') {
    if ($Language -or $Addon -notmatch '^movement-([a-z0-9]+)$') {
        throw 'Use check-addon movement-<language-id> without -Language.'
    }
    $Language = $Matches[1]
    $Command = 'check'
} elseif ($Addon) { throw 'An addon ID applies only to check-addon.' }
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
        } else {
            $receipt.skipped = @('tests')
        }
        Write-RunReceipt $runPaths $receipt
    }
    return $receipt.result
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
    foreach ($target in $targets) { "addons/$($target.Id)/movement" }
} elseif ($Command -eq 'website') { 'website/build' }
else { "workspace/$Command" }
$runId = New-RunId $startedAt $subjects -Label $RunLabel
$sourceIdentity = [ordered]@{
    commit = git -C $root rev-parse HEAD
    dirty = [bool](git --no-optional-locks -C $root status --porcelain | Select-Object -First 1)
    rustPinSha256 = (Get-FileHash -LiteralPath "$PSScriptRoot/windows/rust.psd1").Hash
    toolPinsSha256 = (Get-FileHash -LiteralPath "$PSScriptRoot/windows/packages.psd1").Hash
}
Write-Host "WRECKSHOP $Command run $runId"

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
        Build-Addons -Targets $targets -Verify:($Command -eq 'check') -Rebuild:$Rebuild -BlockedBy $blockedBy
    })
    $matrix.counts = @{
        selected = $targets.Count
        passed = @($matrix.children | Where-Object result -eq 'pass').Count
        failed = @($matrix.children | Where-Object result -eq 'fail').Count
        blocked = @($matrix.children | Where-Object result -eq 'blocked').Count
    }
    $interrupted = $matrix.children | Where-Object result -eq 'interrupted' | Select-Object -First 1
    if ($interrupted) { $matrix.result = 'interrupted' }
    elseif ($blockedBy) { $matrix.result = 'blocked' }
    elseif ($matrix.counts.passed -eq $targets.Count) { $matrix.result = 'pass' }
    else { $matrix.result = 'fail' }
    $matrix.exitCode = if ($matrix.result -eq 'pass') { 0 } else { 1 }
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
if ($matrix.result -in 'pass','fail','blocked' -and $matrix.children.Count -eq $targets.Count) {
    Invoke-LauncherRetention
}
if ($matrix.exitCode) {
    throw "Addon $Command $($matrix.result). See .data/validation/workspace/addons/$runId/result.json."
}
$verb = if ($Command -eq 'check') { 'Verified' } else { 'Built' }
Write-Host "$verb $($targets.Count) addon(s) in .data/exports/addons."
