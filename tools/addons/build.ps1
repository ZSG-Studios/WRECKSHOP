. "$PSScriptRoot/../discovery.ps1"
. "$PSScriptRoot/direct.ps1"
. "$PSScriptRoot/scripts.ps1"
. "$PSScriptRoot/dotnet/build.ps1"

# Input hashes include the runtime sources, corresponding builder and pinned tool versions.
function Get-RuntimeKey([string] $Root, [string] $Profile) {
    $inputs = @("$Root/tools/windows/packages.psd1", "$Root/tools/addons/build.ps1")
    if ($Profile -eq 'dotnet') {
        $inputs += (Get-ChildItem -File -LiteralPath "$Root/tools/addons/dotnet", "$Root/sdk/runtimes/dotnet").FullName
    } else {
        $inputs += "$Root/tools/addons/scripts.ps1", "$Root/sdk/abi/abi.h"
        $inputs += (Get-ChildItem -File -LiteralPath "$Root/sdk/runtimes/$Profile" -Filter 'adapter.*').FullName
    }
    return (Get-FileHash -LiteralPath ($inputs | Sort-Object)).Hash -join ''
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
        if ($old.inputs -eq $key -and $old.module -eq (Get-FileHash -LiteralPath $module).Hash) {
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
        [IO.File]::Move($staged, $module, $true)
        @{ inputs = $key; module = (Get-FileHash -LiteralPath $module).Hash } |
            ConvertTo-Json | Set-Content -LiteralPath $stamp -Encoding utf8
        return $module
    } finally { Pop-Location }
}

# Compiler and linker that produced one language's guest, as the tools report them.
function Get-GuestTools([string] $Language) {
    $wasi = "$($paths.wasi)/bin"
    $clang = Get-ToolVersion "$wasi/clang.exe" '--version'
    $wasmLd = Get-ToolVersion "$wasi/wasm-ld.exe" '--version'
    $own = 'missing: the linker is built into the compiler and reports no version'
    switch ($Language) {
        'rust' {
            Get-ToolVersion "$rust/bin/rustc.exe" '--version'
            Get-ToolVersion "$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe" '-flavor', 'wasm', '--version'
        }
        { $_ -in 'c', 'cpp', 'luau', 'javascript' } { $clang; $wasmLd }
        'typescript' {
            $tsc = Get-ToolVersion "$($paths.ts)/lib/tsc.exe" '--version'
            if ($tsc.StartsWith('missing:') -or $clang.StartsWith('missing:')) { "missing: tsc: $tsc; clang: $clang" }
            else { "$tsc; runtime: $clang" }
            $wasmLd
        }
        'zig' { Get-ToolVersion "$($paths.zig)/zig.exe" 'version'; $own }
        'odin' { Get-ToolVersion "$($paths.odin)/odin.exe" 'version'; $own }
        'c3' { Get-ToolVersion "$($paths.c3)/c3c.exe" '--version'; $own }
        'assemblyscript' { Get-ToolVersion "$($paths.node)/node.exe" "$($paths.asc)/bin/asc.js", '--version'; $own }
        'csharp' { Get-ToolVersion "$($paths.dotnet)/dotnet.exe" '--version'; $wasmLd }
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
                $receipt.inputPaths = @(Get-AddonInputs $addonPackage $profile)
                $receipt.inputs = Get-InputHashes $root $receipt.inputPaths
                $receipt.recordSha256 = Get-RecordHash $Inventory $addonPackage.Id
                $receipt.realmProfiles = @('client', 'server')
                'Validated the shared source path and client and server realm declarations.' |
                    Add-Content -LiteralPath $compilerLog
                $receipt.stage = 'build'
                $compilerLog = "$($runPaths.logs)/build.log"
                "Building $($receipt.addon) ($runId)" | Tee-Object -FilePath $compilerLog | Out-Host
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
                $receipt.build.compiler, $receipt.build.linker = Get-GuestTools $id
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
                    $receipt.counts.fixtures = 1
                    Invoke-Bounded $workerSeconds $worker $fixtureArgs
                    $receipt.counts.passed = 1
                }

                $receipt.stage = 'export'
                [void][IO.Directory]::CreateDirectory((Split-Path -Parent $destination))
                [IO.File]::Move($staged, $destination, $true)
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
