. "$PSScriptRoot/../discovery.ps1"
. "$PSScriptRoot/../tests/abi.ps1"
. "$PSScriptRoot/../windows/toolchain.ps1"
. "$PSScriptRoot/direct.ps1"
. "$PSScriptRoot/scripts.ps1"
. "$PSScriptRoot/dotnet/build.ps1"

# Bind filenames as well as bytes. The .NET image is built by the workspace Rust packer.
function Get-RuntimeKey([string] $Root, [string] $Profile) {
    $inputs = @('tools/windows/packages.psd1', 'tools/workspace.ps1', 'tools/addons/build.ps1', "sdk/runtimes/$Profile")
    if ($Profile -eq 'dotnet') {
        $inputs += 'Cargo.toml', 'Cargo.lock', '.cargo', 'tools/windows/rust.psd1', 'tools/addons/dotnet'
    } else {
        $inputs += 'tools/addons/scripts.ps1', 'sdk/abi/abi.h'
    }
    $files = Get-InputHashes $Root $inputs
    [string[]] $names = @($files.Keys)
    [Array]::Sort($names, [StringComparer]::Ordinal)
    $rows = foreach ($name in $names) { "$($files[$name])  $name" }
    return Get-TextHash ($rows -join [char]10)
}

function Get-RuntimeModule([string] $Profile) {
    $sdkRoot = "$root/sdk"
    $work = "$data/build/addons/runtimes/$Profile"
    $runtimeExports = "$data/exports/addons/runtimes"
    $module = "$runtimeExports/$Profile.wasm"
    $stamp = "$work/receipt.json"
    $key = Get-RuntimeKey $root $Profile
    if (!$Rebuild -and (Test-Path -LiteralPath $stamp) -and (Test-Path -LiteralPath $module)) {
        $old = Get-Content -LiteralPath $stamp -Raw | ConvertFrom-Json
        if ($old.inputs -is [string] -and $old.inputs -ceq $key -and
            $old.module -is [string] -and $old.module -ceq (Get-FileHash -LiteralPath $module).Hash) {
            "Reusing $Profile.wasm" | Tee-Object -FilePath $compilerLog -Append | Out-Host
            return $module
        }
    }
    "Compiling $Profile.wasm" | Tee-Object -FilePath $compilerLog -Append | Out-Host
    [void][IO.Directory]::CreateDirectory($work)
    [void][IO.Directory]::CreateDirectory($runtimeExports)
    $staged = "$work/$([guid]::NewGuid().ToString('N')).wasm"
    Push-Location -LiteralPath $work
    try {
        if ($Profile -eq 'dotnet') { Build-ManagedRuntime $staged }
        else { Build-ScriptRuntime $Profile $staged }
        if ((Get-RuntimeKey $root $Profile) -cne $key) { throw "Inputs changed while compiling $Profile.wasm" }
        # Prepare a complete stamp first. An interrupted replacement leaves either a matching pair or a cache miss.
        $digest = (Get-FileHash -LiteralPath $staged).Hash
        $pending = "$staged.json"
        @{ inputs = $key; module = $digest } | ConvertTo-Json | Set-Content -LiteralPath $pending -Encoding utf8
        [IO.File]::Move($staged, $module, $true)
        if ((Get-FileHash -LiteralPath $module).Hash -cne $digest) { throw "Published $Profile.wasm changed." }
        [IO.File]::Move($pending, $stamp, $true)
        return $module
    } finally { Pop-Location }
}

# Compiler and linker that produced one language's guest, as the tools report them.
function Get-GuestTools([string] $Language) {
    $wasi = "$($paths.wasi)/bin"
    $own = 'missing: the linker is built into the compiler and reports no version'
    switch ($Language) {
        'rust' {
            Get-ToolVersion "$rust/bin/rustc.exe" '--version'
            Get-ToolVersion "$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe" '-flavor', 'wasm', '--version'
        }
        { $_ -in 'c', 'cpp', 'luau' } {
            Get-ToolVersion "$wasi/clang.exe" '--version'
            Get-ToolVersion "$wasi/wasm-ld.exe" '--version'
        }
        'zig' { Get-ToolVersion "$($paths.zig)/zig.exe" 'version'; $own }
        'odin' { Get-ToolVersion "$($paths.odin)/odin.exe" 'version'; $own }
        'c3' { Get-ToolVersion "$($paths.c3)/c3c.exe" '--version'; $own }
        'assemblyscript' { Get-ToolVersion "$($paths.node)/node.exe" "$($paths.asc)/bin/asc.js", '--version'; $own }
        'csharp' {
            Get-ToolVersion "$($paths.dotnet)/dotnet.exe" '--version'
            Get-ToolVersion "$wasi/wasm-ld.exe" '--version'
        }
        default { "missing: no compiler is recorded for $Language"; $own }
    }
}

function Build-Addons {
    param([object[]] $Packages, [object[]] $Targets, [hashtable] $Inventory,
        [switch] $Verify, [switch] $Rebuild, [string] $BlockedBy)
    $worker = "$data/build/debug/wreckshop-worker.exe"
    # Ten times the slowest package measured on 27 December 2026.
    $workerSeconds = 600
    $runtimes = @{}
    foreach ($addonPackage in $Packages) {
        $id = $addonPackage.Language
        $target = $Targets | Where-Object Id -eq $id
        $profile = if ($target) { $target.Profile } else { 'none' }
        $suite = $Inventory.Suites | Where-Object Id -ceq $addonPackage.Suite
        $subject = $addonPackage.Path
        $packageRoot = "$root/$subject"
        $runPaths = Get-RunPaths $subject
        $receipt = New-RunReceipt $subject $launcherInvocation
        $receipt.addon = $addonPackage.Id
        $receipt.version = $addonPackage.Version
        $receipt.language = $id
        $receipt.profile = $profile
        $receipt.abi = $suite.Abi
        $receipt.suite = $addonPackage.Suite
        $receipt.realm = 'shared'
        $receipt.counts = @{ fixtures = 0; passed = 0 }
        $receipt.skipped = @(@{ what = 'client and server execution'; reason = 'no live host until LIVE-01' })
        if (!$Verify) { $receipt.skipped += @{ what = 'shared worker fixture'; reason = 'the addons command only builds' } }
        $receipt.build.role = 'guest'
        $receipt.build.target = 'wasm32'
        $receipt.required = 'compiler', 'artifacts'

        $work = "$data/build/$subject"
        $file = if ($profile -eq 'direct') { 'addon.wasm' } else { $target.File }
        $staged = "$work/$file"
        $destination = "$data/exports/$subject/$file"
        $compilerLog = $null
        try {
            if (!$target) { throw "No compiler target for $($addonPackage.Id)" }
            if ($BlockedBy) {
                $receipt.result = 'blocked'
                $receipt.blockedBy = Get-RunRelativePath $runPaths.validation $BlockedBy
                $receipt.skipped += @{ what = 'package build and shared worker fixture'; reason = 'the worker build failed' }
            } else {
                [void][IO.Directory]::CreateDirectory($runPaths.logs)
                $receipt.stage = 'metadata'
                $compilerLog = "$($runPaths.logs)/validation.log"
                "Checking $subject package metadata" | Set-Content -LiteralPath $compilerLog
                $problems = @(Test-Package $root $addonPackage $Inventory)
                if ($problems) { throw ($problems -join "`n") }
                if ($suite.Runner -cne 'worker') { throw "No runner for suite $($addonPackage.Suite)" }
                if ($Verify) { Assert-MovementWorkerSuite $suite }
                $receipt.inputPaths = @(Get-AddonInputs $addonPackage $profile)
                $receipt.inputs = Get-InputHashes $root $receipt.inputPaths
                $receipt.recordSha256 = Get-RecordHash $Inventory $addonPackage.Id
                $receipt.realmProfiles = @('client', 'server')
                'Validated the shared source path and client and server realm declarations.' |
                    Add-Content -LiteralPath $compilerLog
                $receipt.stage = 'build'
                $compilerLog = "$($runPaths.logs)/build.log"
                "Building $($receipt.addon) ($runId)" | Tee-Object -FilePath $compilerLog | Out-Host
                # A missing tool must fail before replacing any runtime or guest export.
                $receipt.build.compiler, $receipt.build.linker = Get-GuestTools $id
                $tools = @('compiler')
                if ($id -in 'rust', 'c', 'cpp', 'luau', 'csharp') {
                    $tools += 'linker'
                    $receipt.required += 'linker'
                }
                foreach ($field in $tools) {
                    $version = $receipt.build[$field]
                    if ($version -isnot [string] -or !$version -or $version.StartsWith('missing:')) {
                        throw "Receipt lacks a required field: build.$field"
                    }
                }
                [void][IO.Directory]::CreateDirectory($work)
                Push-Location -LiteralPath $work
                try {
                    if ($profile -eq 'direct') {
                        Build-DirectGuest $id $staged
                        $module = $staged
                    } else {
                        if (!$runtimes.ContainsKey($profile)) { $runtimes[$profile] = Get-RuntimeModule $profile }
                        $module = $runtimes[$profile]
                        if ($profile -eq 'dotnet') { Build-ManagedPayload $staged $addonPackage.Assemblies }
                        else { Build-ScriptPayload $id $staged }
                    }
                } finally { Pop-Location }

                $receipt.moduleSha256 = (Get-FileHash -LiteralPath $module).Hash
                $receipt.artifactSha256 = (Get-FileHash -LiteralPath $staged).Hash
                $receipt.build.artifacts = [ordered]@{ module = $receipt.moduleSha256; payload = $receipt.artifactSha256 }
                if ($Verify) {
                    $receipt.stage = 'worker'
                    $compilerLog = "$($runPaths.logs)/test.log"
                    "Running suite $($addonPackage.Suite) in the worker." |
                        Set-Content -LiteralPath $compilerLog
                    [void][IO.Directory]::CreateDirectory($runPaths.testing)
                    $fixtureArtifact = "$($runPaths.testing)/$file"
                    Copy-Item -LiteralPath $staged -Destination $fixtureArtifact
                    $fixtureArgs = if ($profile -eq 'direct') { @('--check-addon', $profile, $fixtureArtifact) }
                        else { @('--check-addon', $profile, $module, $fixtureArtifact) }
                    $loadedModule = if ($profile -ceq 'direct') { $fixtureArtifact } else { $module }
                    if ((Get-FileHash -LiteralPath $fixtureArtifact).Hash -cne $receipt.artifactSha256 -or
                        (Get-FileHash -LiteralPath $loadedModule).Hash -cne $receipt.moduleSha256) {
                        throw 'The selected worker inputs differ from the built guest.'
                    }
                    $receipt.workerSha256 = Get-ArtifactHash $worker
                    if ($receipt.workerSha256 -cnotmatch '\A[A-F0-9]{64}\z') { throw 'Missing worker artifact.' }
                    $receipt.counts.fixtures = 1
                    $receipt.counts.started = 0
                    $workerLog = $compilerLog
                    try { Invoke-Bounded $workerSeconds $worker $fixtureArgs $receipt.counts }
                    finally {
                        # Diagnostics stay in the receipt, never appended to the captured worker bytes.
                        $compilerLog = $null
                        $receipt.testLogSha256 = (Get-FileHash -LiteralPath $workerLog).Hash
                    }
                    if ((Get-ArtifactHash $worker) -cne $receipt.workerSha256 -or
                        (Get-FileHash -LiteralPath $fixtureArtifact).Hash -cne $receipt.artifactSha256 -or
                        (Get-FileHash -LiteralPath $loadedModule).Hash -cne $receipt.moduleSha256) {
                        throw 'The worker or guest changed during verification.'
                    }
                    $lines = @(Read-GuestWorkerLog $addonPackage.Id $workerLog $receipt.testLogSha256)
                    $verdict = @(Compare-GuestCases $addonPackage.Id @(Get-WireCases $Inventory) $lines)
                    if ($verdict) { throw ($verdict -join [Environment]::NewLine) }
                    $receipt.counts.passed = 1
                }

                $receipt.stage = 'export'
                [void][IO.Directory]::CreateDirectory((Split-Path -Parent $destination))
                # The worker reads a copy. Bind the separate publication source to those bytes too.
                if ((Get-FileHash -LiteralPath $staged).Hash -cne $receipt.artifactSha256) {
                    throw 'The staged guest changed before publication.'
                }
                [IO.File]::Move($staged, $destination, $true)
                $publishedModule = if ($profile -ceq 'direct') { $destination } else { $module }
                if ((Get-FileHash -LiteralPath $destination).Hash -cne $receipt.artifactSha256 -or
                    (Get-FileHash -LiteralPath $publishedModule).Hash -cne $receipt.moduleSha256) {
                    throw 'Published guest bytes differ from the build receipt.'
                }
                $receipt.export = Get-RunRelativePath $runPaths.validation $destination
                $receipt.exitCode = 0
                $receipt.result = 'pass'
                $receipt.stage = 'complete'
            }
        } catch {
            $receipt.result = 'fail'
            if ($null -eq $receipt.exitCode) { $receipt.exitCode = 1 }
            $receipt.error = $_.Exception.Message
            if ($compilerLog) { $receipt.error | Add-Content -LiteralPath $compilerLog }
            Write-Host "$($receipt.addon) failed at $($receipt.stage): $($receipt.error)"
        } finally {
            Write-RunReceipt $runPaths $receipt
        }
        [ordered]@{
            addon = $receipt.addon
            result = $receipt.result
            receipt = Get-RunRelativePath $matrixPaths.validation "$($runPaths.validation)/result.json"
        }
    }
}
