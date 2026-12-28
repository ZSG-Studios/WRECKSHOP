#Requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('setup','doctor','list','build','build-client','build-server','build-incompatible-client','play-client','play-server','role-graph','live-normalize','test','addons','check','check-addon','website','layout','consumers','consumers-built','target','abi','world','startup','stale')]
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
    [string] $RunLabel,
    [string] $ServerAddress,
    [string] $ConnectionFile,
    [string] $Bind,
    [string] $SessionDir,
    [ValidateNotNullOrWhiteSpace()][string] $ValidationDirectory,
    [ValidateNotNullOrWhiteSpace()][string] $LogDirectory,
    [ValidateNotNullOrWhiteSpace()][string] $InterruptionReceiptFile,
    [ValidateNotNullOrWhiteSpace()][string] $PeerExpiryReceiptFile
)

$ErrorActionPreference = 'Stop'
$roleOptionCount = 0
foreach ($name in 'ServerAddress', 'ConnectionFile', 'Bind', 'SessionDir') {
    if ($PSBoundParameters.ContainsKey($name)) { $roleOptionCount++ }
}
if ($Command -eq 'live-normalize') {
    if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT', 'Process')) {
        throw 'live-normalize requires the primary workspace.'
    }
    if (!$ValidationDirectory -or !$LogDirectory -or
        @($PSBoundParameters.Keys | Where-Object {
            $_ -notin 'Command','ValidationDirectory','LogDirectory','InterruptionReceiptFile','PeerExpiryReceiptFile'
        }).Count) {
        throw 'Use live-normalize -ValidationDirectory <directory> -LogDirectory <directory> with optional independent receipt files.'
    }
    $validationInputs = @{
        Launcher = Join-Path $ValidationDirectory 'launcher.json'
        Receipt = Join-Path $ValidationDirectory 'result.json'
        Plan = Join-Path $ValidationDirectory 'materialized-plan.json'
    }
    $traceInputs = @{
        Expected = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/tests/multiplayer/expected.psd1"
        LogDirectory = $LogDirectory
    }
    foreach ($name in $validationInputs.Keys) {
        $traceInputs[$name] = Get-Content -LiteralPath $validationInputs[$name] -Raw | ConvertFrom-Json -AsHashtable
    }
    if ($traceInputs.Receipt.launcherSha256 -cne (Get-FileHash -LiteralPath $validationInputs.Launcher).Hash -or
        $traceInputs.Launcher.materializedPlanSha256 -cne (Get-FileHash -LiteralPath $validationInputs.Plan).Hash -or
        $traceInputs.Receipt.materializedPlanSha256 -cne $traceInputs.Launcher.materializedPlanSha256) {
        throw 'Launcher and materialized plan must match the completed collection receipt.'
    }
    if ($InterruptionReceiptFile) {
        $traceInputs.InterruptionReceipt = Get-Content -LiteralPath $InterruptionReceiptFile -Raw | ConvertFrom-Json -AsHashtable
    }
    if ($PeerExpiryReceiptFile) {
        $traceInputs.PeerExpiryReceipt = Get-Content -LiteralPath $PeerExpiryReceiptFile -Raw | ConvertFrom-Json -AsHashtable
    }
    . "$PSScriptRoot/live/trace.ps1"
    ConvertFrom-LiveTrace @traceInputs | ConvertTo-Json -Depth 32 -WarningAction Stop
    return
}
if ($ValidationDirectory -or $LogDirectory -or $InterruptionReceiptFile -or $PeerExpiryReceiptFile) {
    throw 'Live trace inputs require live-normalize.'
}
if ($Command -in 'build-client','build-server','build-incompatible-client','play-client','play-server','role-graph') {
    if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT', 'Process')) {
        throw 'Live role commands require the primary workspace build.'
    }
    if ($Language -or $Rebuild -or $Steam -or $PSBoundParameters.ContainsKey('KeepRuns') -or
        $PSBoundParameters.ContainsKey('RunLabel')) {
        throw "Unsupported option for $Command."
    }
    $role = if ($Command -like '*-client') { 'client' } else { 'server' }
    $buildingRole = $Command -like 'build-*'
    if ($buildingRole -or $Command -eq 'role-graph') {
        if ($PSBoundParameters.ContainsKey('Addon') -or $roleOptionCount) {
            throw "$Command accepts only -Offline."
        }
    } elseif ($Offline -or [string]::IsNullOrWhiteSpace($Addon) -or $roleOptionCount -ne 2 -or
        ($role -eq 'client' -and ([string]::IsNullOrWhiteSpace($ServerAddress) -or [string]::IsNullOrWhiteSpace($ConnectionFile))) -or
        ($role -eq 'server' -and ([string]::IsNullOrWhiteSpace($Bind) -or [string]::IsNullOrWhiteSpace($SessionDir)))) {
        throw 'Use play-client <experience> -ServerAddress <address> -ConnectionFile <file> or play-server <experience> -Bind <address> -SessionDir <directory>.'
    }
    . "$PSScriptRoot/workspace.ps1"
    Assert-ValidationMain
    . "$PSScriptRoot/windows/toolchain.ps1"
    . "$PSScriptRoot/live/roles.ps1"
    if ($Command -eq 'build-incompatible-client') {
        Invoke-IncompatibleLiveClientBuild
        return
    }
    if ($Command -eq 'role-graph') {
        . "$PSScriptRoot/live/graph.ps1"
        Invoke-InWorkspace { Assert-LiveRoleTarget }
        $serverGraph = @(Get-LiveRoleCargoTree -Role server -Target $pin.Target -Offline:$Offline)
        $clientGraph = @(Get-LiveRoleCargoTree -Role client -Target $pin.Target -Offline:$Offline)
        $result = Assert-LiveRoleGraphs $root $serverGraph $clientGraph
        $rolePaths = Get-LiveRolePaths
        [ordered]@{
            target = $pin.Target
            expectedImages = [ordered]@{ client = $rolePaths.Client; server = $rolePaths.Server }
            server = $serverGraph
            client = $clientGraph
            clientControl = $result.ClientControl
            typeOnly = $result.TypeOnly
        } | ConvertTo-Json -Depth 4
        return
    }
    if ($buildingRole) {
        Invoke-LiveRoleBuild $role -Offline:$Offline
        return
    }
    if ($role -eq 'client') { Invoke-LiveRolePlay $role $Addon $ServerAddress $ConnectionFile }
    else { Invoke-LiveRolePlay $role $Addon $Bind $SessionDir }
    exit $LASTEXITCODE
}
if ($roleOptionCount) { throw 'Live play options require play-client or play-server.' }

if ($Command -in 'setup','doctor','list' -and
    ($PSBoundParameters.ContainsKey('KeepRuns') -or $PSBoundParameters.ContainsKey('RunLabel'))) {
    throw '-KeepRuns and -RunLabel apply to build, test, addons, check, check-addon, website, layout, consumers, consumers-built, target, abi, world or startup.'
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
if ($Command -eq 'stale' -and ($Language -or $Offline -or $Rebuild -or $Steam)) { throw 'stale takes no options.' }
if ($Language -and $Command -notin 'list','addons','check') { throw '-Language applies to list, addons or check.' }
if ($Rebuild -and $Command -notin 'addons','check') { throw '-Rebuild applies to addons or check.' }
if ($Command -eq 'setup') {
    & "$PSScriptRoot/windows/setup.ps1" -Offline:$Offline
    return
}
. "$PSScriptRoot/workspace.ps1"
. "$PSScriptRoot/windows/toolchain.ps1"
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
# Reports which retained results still describe the checkout.
if ($Command -eq 'stale') {
    $subjects = @($inventory.Subjects | Where-Object State -eq 'current' | ForEach-Object Id) + $addonPackages.Path
    foreach ($subject in $subjects) {
        foreach ($run in Get-ChildItem -LiteralPath "$data/validation/$subject" -Directory -ErrorAction SilentlyContinue) {
            $file = "$($run.FullName)/result.json"
            if (!(Test-Path -LiteralPath $file -PathType Leaf)) { Write-Output "$subject/$($run.Name) stale: no receipt"; continue }
            # One broken receipt must not hide the rest.
            try {
                $receipt = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json -ErrorAction Stop
                if (!$receipt.result) { throw 'no result' }
                $failure = if ($receipt.result -cne 'pass') { ", receipt result $($receipt.result)" }
                Write-Output "$subject/$($run.Name) $(Get-ReceiptState $root $inventory $receipt)$failure"
            } catch { Write-Output "$subject/$($run.Name) invalid: the receipt cannot be read" }
        }
    }
    return
}
if ($Command -eq 'doctor') {
    Invoke-InWorkspace {
        $findings = @(Get-ToolchainFindings)
        if ($findings) {
            throw "$($findings -join "`n")`nRun setup."
        }
        Invoke-Compiler "$rust/bin/rustc.exe" --version
        Invoke-LoggedCargo '--version'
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
        Write-Host "Luau $($toolPackages.luau.Directory.Split('/')[1]) compiler and VM sources"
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
    $isWorker = $Subject -eq 'game/runtime/addon-worker/build'
    $receipt.build.role = if ($isWorker) { 'addon-worker' } else { 'host workspace, default features; no separate server role is built' }
    $receipt.required = 'compiler', 'linker', 'artifacts'
    try {
        # Asking a program for its version starts it.
        if ($IsWindows) { Assert-RecordedCompiler }
        $receipt.build.compiler = Get-ToolVersion "$rust/bin/rustc.exe" '--version'
        $receipt.build.linker = Get-ToolVersion "$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe" '-flavor', 'gnu', '--version'
        $receipt.inputPaths = @(if ($isWorker) {
                Get-BuildInputs; 'game/runtime/addon-worker', 'game/runtime/bindings', 'engine/wasmtime'
            } else { Get-WorkspaceInputs })
        $receipt.inputs = Get-InputHashes $root $receipt.inputPaths
        & "$PSScriptRoot/cargo.ps1" @cargoArgs 2>&1 | Tee-Object -FilePath $log -Append | Out-Host
        $receipt.exitCode = $LASTEXITCODE
        $receipt.result = if ($receipt.exitCode -eq 0) { 'pass' } else { 'fail' }
        if ($cargoArgs[0] -eq 'test') {
            $lines = @(Get-Content -LiteralPath $log)
            $tests = Compare-CargoTests $lines $inventory
            $receipt.counts = $tests.Counts
            $receipt.skipped = $tests.Skipped
            $receipt.build.artifacts = Get-TestArtifacts $lines
            Set-CaseResult $receipt $tests.Problems
            if ($receipt.result -eq 'pass') { Set-CaseResult $receipt @(Compare-Catalog) }
        } else {
            $receipt.skipped = @(@{ what = 'tests'; reason = "the $($cargoArgs[0]) command does not run tests" })
            $names = if ($isWorker) { 'wreckshop-worker' } else { 'wreckshop', 'wreckshop-worker' }
            $artifacts = [ordered]@{}
            foreach ($name in $names) { $artifacts[$name] = Get-ArtifactHash "$data/build/debug/$name.exe" }
            $receipt.build.artifacts = $artifacts
        }
    } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] {
        throw
    } catch {
        $receipt.exitCode = 1
        $receipt.result = 'fail'
        $receipt.error = $_.Exception.Message
        $receipt.error | Tee-Object -FilePath $log -Append | Out-Host
    } finally {
        Write-RunReceipt $runPaths $receipt
    }
    return $receipt.result
}

# Hashes of the test binaries Cargo says it ran.
function Get-TestArtifacts([string[]] $Lines) {
    $artifacts = [ordered]@{}
    foreach ($line in $Lines) {
        if ($line -cmatch '^\s*Running .*\((.+-[0-9a-f]{16}(?:\.exe)?)\)\s*$') {
            $path = [IO.Path]::Combine($root, $Matches[1])
            $artifacts[[IO.Path]::GetFileName($path)] = Get-ArtifactHash $path
        }
    }
    if (!$artifacts.Count) { return 'missing: Cargo named no test binary' }
    return $artifacts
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
    # PowerShell drops a bare -- when it calls a script, so it goes in the array.
    $cargo += '--', '--catalog'
    $lines = @(& "$PSScriptRoot/cargo.ps1" @cargo)
    if ($LASTEXITCODE) { return "results: --catalog exited with code $LASTEXITCODE" }
    if (($lines -join "`n") -cne ($inventory.Catalog -join "`n")) {
        return "results: --catalog differs: $($lines -join ', ')"
    }
}

function Invoke-LauncherRetention {
    $diskSampler.State.stop = $true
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
if (($isAddonRun -or $Command -eq 'abi') -and !$IsWindows) { throw 'The addon toolchain currently targets Windows x64.' }
if ($Command -eq 'world' -and !$IsWindows) { throw 'The world check currently targets Windows x64.' }
if ($isAddonRun) {
    # A language the catalog lacks stays expected, so its package fails instead of vanishing.
    $requested = if ($Language) { @($targets.Id) } else { @($inventory.Languages) }
    $addonPackages = @($addonPackages | Where-Object { $_.Language -in $requested })
}
# Commands that run source checks and their controls; each prints PASS or FAIL per control.
$scriptRuns = @{
    layout = @{ Subject = 'workspace/discovery'; Suite = 'discovery'; Scripts = 'tests/layout.ps1', 'tests/discovery.ps1' }
    target = @{ Subject = 'workspace/target'; Suite = 'target-source', 'target-installed'; Scripts = @('tests/target.ps1') }
    consumers = @{ Subject = 'workspace/consumers'; Suite = 'consumers'; Scripts = @('tests/consumers.ps1') }
    'consumers-built' = @{ Subject = 'workspace/consumers-built'; Suite = 'consumers-built'; Scripts = @('tests/consumers-built.ps1') }
}
$subjects = if ($isAddonRun) {
    'workspace/addons'
    if ($Command -eq 'check') { 'game/runtime/addon-worker/build' }
    foreach ($addonPackage in $addonPackages) { $addonPackage.Path }
} elseif ($Command -eq 'website') { 'website/build' }
elseif ($scriptRuns.ContainsKey($Command)) { $scriptRuns[$Command].Subject }
elseif ($Command -eq 'startup') { "$($experience[0].Path)/startup" }
elseif ($Command -eq 'abi') { 'game/runtime/addon-worker/abi', 'game/runtime/addon-worker/build' + $addonPackages.Path }
elseif ($Command -eq 'world') { 'game/platform/world' }
else { "workspace/$Command" }
$runId = New-RunId $startedAt $subjects -Label $RunLabel
$diskSampler = Start-DiskSampler $root
# Git also searches upward. Without its own repository this folder would record another checkout's commit.
$prefix = git -C $root rev-parse --show-prefix
if ($LASTEXITCODE -or $prefix) { throw "$root is not the top of a Git checkout, so a run cannot name its commit." }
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

if ($scriptRuns.ContainsKey($Command)) {
    $run = $scriptRuns[$Command]
    $runPaths = Get-RunPaths $run.Subject
    $receipt = New-RunReceipt $run.Subject $launcherInvocation
    if ($Command -eq 'target') {
        $receipt.build.role = 'checks of the installed tools and the last build'
        $receipt.build.artifacts = [ordered]@{}
        foreach ($name in 'wreckshop', 'wreckshop-worker') {
            $receipt.build.artifacts[$name] = Get-ArtifactHash "$data/build/debug/$name.exe"
        }
    } else {
        $receipt.build.role = 'source checks'
        $receipt.build.artifacts = 'missing: this command builds nothing'
    }
    $receipt.build.compiler = 'missing: this command compiles nothing'
    $receipt.build.linker = 'missing: this command links nothing'
    [void][IO.Directory]::CreateDirectory($runPaths.logs)
    $log = "$($runPaths.logs)/validation.log"
    $expected = @($inventory.Suites | Where-Object Id -cin $run.Suite | ForEach-Object Cases)
    $executed = @()
    try {
        $receipt.inputPaths = @(if ($Command -eq 'target') { Get-TargetInputs $root } else { Get-LayoutInputs $inventory })
        if ($Command -eq 'consumers') {
            . "$PSScriptRoot/consumers.ps1"
            $receipt.inputPaths += 'README.md', 'AGENTS.md', 'CLAUDE.md', 'THIRD-PARTY-NOTICES.md', 'documents', 'editor', 'website', 'markdowns'
            # Open work keeps the result from reading as an R0 pass.
            $open = @(Get-OpenWork (Get-ConsumerList))
            $receipt.r0 = $open ? 'incomplete' : 'complete'
            $receipt.skipped = @($open | ForEach-Object { @{ what = $_; reason = 'R0 is incomplete' } })
        } elseif ($Command -eq 'consumers-built') {
            . "$PSScriptRoot/consumers.ps1"
            $receipt.build.role = 'built artifacts'
            $receipt.expected = Get-ExpectedHash (Get-ConsumerList)
        }
        $receipt.inputs = Get-InputHashes $root $receipt.inputPaths
        Set-Content -LiteralPath $log -Value "$Command checks"
        foreach ($script in $run.Scripts) {
            & "$PSScriptRoot/$script" *>&1 | Tee-Object -FilePath $log -Append | Out-Host
        }
        $executed = @(Select-String -LiteralPath $log -CaseSensitive -Pattern '^(?:PASS|FAIL) (\S+)$' |
            ForEach-Object { $_.Matches[0].Value.Split(' ')[1] })
        $passed = @(Select-String -LiteralPath $log -CaseSensitive -Pattern '^PASS (\S+)$')
        # A named result of a closing check reads this list.
        $receipt.checks = @($passed | ForEach-Object { $_.Matches[0].Groups[1].Value })
        $receipt.counts = @{ expected = $expected.Count; executed = $executed.Count; passed = $passed.Count
            failed = $executed.Count - $passed.Count; skipped = @($receipt.skipped).Count }
        $receipt.result = 'pass'
        $receipt.exitCode = 0
        $problems = @(Compare-Cases $expected $executed)
        if ($passed.Count -ne $executed.Count) { $problems += 'results: a control failed' }
        Set-CaseResult $receipt $problems
        if ($receipt.result -eq 'pass' -and $receipt.r0 -eq 'incomplete') {
            $receipt.result = 'blocked'
            $receipt.exitCode = 1
            "R0 incomplete: $($receipt.skipped.what -join '; ')" | Tee-Object -FilePath $log -Append | Out-Host
        }
    } catch {
        $receipt.result = 'fail'
        $receipt.exitCode = 1
        $receipt.error = $_.Exception.Message
        $receipt.error | Tee-Object -FilePath $log -Append | Out-Host
    } finally { Write-RunReceipt $runPaths $receipt }
    Invoke-LauncherRetention
    if ($receipt.result -ne 'pass') { throw "$Command $($receipt.result). See .data/logs/$($run.Subject)/$runId." }
    return
}

if ($Command -eq 'abi') {
    . "$PSScriptRoot/addons/build.ps1"
    . "$PSScriptRoot/tests/abi.ps1"
    # Build-Addons records each child beside this run.
    $matrixPaths = Get-RunPaths $subjects[0]
    $receipt = New-RunReceipt $subjects[0] $launcherInvocation
    $receipt.build.role = 'addon-worker and every guest'
    $receipt.required = 'compiler', 'linker', 'artifacts'
    [void][IO.Directory]::CreateDirectory($matrixPaths.logs)
    $log = "$($matrixPaths.logs)/test.log"
    try {
        # A refused toolchain must leave a failed receipt.
        $receipt.build.compiler = Get-ToolVersion "$rust/bin/rustc.exe" '--version'
        $receipt.build.linker = Get-ToolVersion "$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe" '-flavor', 'gnu', '--version'
        $receipt.inputPaths = @(Get-AbiInputs)
        $receipt.inputs = Get-InputHashes $root $receipt.inputPaths
        if ((Invoke-CargoRun $subjects[1] @('build', '-p', 'wreckshop-worker')) -ne 'pass') { throw 'The worker build failed.' }
        $worker = Get-ArtifactHash "$data/build/debug/wreckshop-worker.exe"
        $children = @(Invoke-InWorkspace { Build-Addons -Packages $addonPackages -Targets $targets -Inventory $inventory -Verify })
        # Read what each guest left on disk instead of trusting the list just returned.
        $guests = foreach ($addonPackage in $addonPackages) {
            $runPaths = Get-RunPaths $addonPackage.Path
            $child = "$($runPaths.validation)/result.json"
            $guest = [ordered]@{ addon = $addonPackage.Id; result = 'not run' }
            if ($addonPackage.Id -cin $children.addon -and (Test-Path -LiteralPath $child -PathType Leaf)) {
                $result = Get-Content -LiteralPath $child -Raw | ConvertFrom-Json
                $guest.result = $result.result
                $guest.error = $result.error
                $guest.profile = $result.profile
                $guest.receipt = Get-RunRelativePath $matrixPaths.validation $child
                $guest.moduleSha256 = $result.moduleSha256
                $guest.artifactSha256 = $result.artifactSha256
                $guest.log = @(Get-Content -LiteralPath "$($runPaths.logs)/test.log" -ErrorAction SilentlyContinue)
            }
            $guest
        }
        $cargoArgs = @('test', '-p', 'wreckshop-worker', '--locked')
        if ($Offline) { $cargoArgs += '--offline' }
        "cargo $($cargoArgs -join ' ')" | Set-Content -LiteralPath $log
        & "$PSScriptRoot/cargo.ps1" @cargoArgs 2>&1 | Tee-Object -FilePath $log -Append | Out-Host
        $receipt.exitCode = $LASTEXITCODE
        $lines = @(Get-Content -LiteralPath $log)
        $artifacts = Get-TestArtifacts $lines
        if ($artifacts -is [string]) { throw "build.artifacts $artifacts" }
        $artifacts['wreckshop-worker'] = $worker
        $receipt.build.artifacts = $artifacts
        $receipt.result = if ($receipt.exitCode) { 'fail' } else { 'pass' }
        Set-CaseResult $receipt @(Compare-AbiRun $inventory $guests $lines $receipt | Where-Object { $_ })
        foreach ($guest in $guests) { $guest.Remove('log') }
        $receipt.guests = @($guests)
    } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] {
        throw
    } catch {
        $receipt.result = 'fail'
        $receipt.exitCode = 1
        $receipt.error = $_.Exception.Message
        $receipt.error | Tee-Object -FilePath $log -Append | Out-Host
    } finally { Write-RunReceipt $matrixPaths $receipt }
    Invoke-LauncherRetention
    if ($receipt.result -ne 'pass') { throw "ABI $($receipt.result). See .data/validation/$($subjects[0])/$runId/result.json." }
    Write-Host "ABI v2 verified: $($receipt.counts.passed) of $($receipt.counts.expected) cases, $($receipt.counts.guests) guests."
    return
}

if ($Command -eq 'world') {
    . "$PSScriptRoot/tests/world.ps1"
    try { Invoke-WorldCheck $inventory }
    finally { Invoke-LauncherRetention }
    return
}

if ($Command -eq 'startup') {
    $startupPaths = Get-RunPaths $subjects
    $receipt = New-RunReceipt $subjects $launcherInvocation
    $startupSuite = $inventory.Suites | Where-Object Id -ceq 'startup'
    $expected = @($startupSuite.Pass) + @($startupSuite.Refused) + @($startupSuite.Control)
    [void][IO.Directory]::CreateDirectory($startupPaths.logs)
    $buildLog = "$($startupPaths.logs)/build.log"
    $testLog = "$($startupPaths.logs)/test.log"
    $cargoFlags = @('--locked', '-p', 'wreckshop')
    if ($Offline) { $cargoFlags += '--offline' }
    $receipt.build.role = 'client executable, started without a window'
    $receipt.required = 'compiler', 'linker', 'artifacts'
    try {
        $receipt.build.compiler = Get-ToolVersion "$rust/bin/rustc.exe" '--version'
        $receipt.build.linker = Get-ToolVersion "$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe" '-flavor', 'gnu', '--version'
        $receipt.inputPaths = @(Get-WorkspaceInputs; 'tools/tests/startup.ps1', 'tools/tests/ProcessTree.cs')
        $receipt.inputs = Get-InputHashes $root $receipt.inputPaths
        $declared = (Read-Manifest $root "$($experience[0].Path)/tests/validation.toml").suite
        if ($declared -cne 'startup') { throw "inventory: unknown suite $declared in $($experience[0].Path)" }
        & "$PSScriptRoot/cargo.ps1" build @cargoFlags 2>&1 | Tee-Object -FilePath $buildLog | Out-Host
        if ($LASTEXITCODE) { throw "Cargo build failed with code $LASTEXITCODE" }
        $dependencies = @(& "$PSScriptRoot/cargo.ps1" tree @cargoFlags --prefix none --edges normal)
        if ($LASTEXITCODE) { throw 'Cargo could not list the dependencies.' }
        $program = "$data/build/debug/wreckshop.exe"
        $receipt.build.artifacts = [ordered]@{ wreckshop = Get-ArtifactHash $program }
        & "$PSScriptRoot/tests/startup.ps1" -Program $program -Dependencies $dependencies -Work $startupPaths.testing *>&1 |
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
$matrix.build.role = 'addon matrix'
$matrix.build.compiler = 'missing: recorded per package in the child receipts'
$matrix.build.linker = 'missing: recorded per package in the child receipts'
$matrix.build.artifacts = 'missing: recorded per package in the child receipts'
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
        executed = @($matrix.children | Where-Object result -in 'pass', 'fail').Count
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
