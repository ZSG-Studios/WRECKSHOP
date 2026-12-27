. "$PSScriptRoot/direct.ps1"
. "$PSScriptRoot/scripts.ps1"
. "$PSScriptRoot/dotnet/build.ps1"

# Input hashes include the runtime sources, corresponding builder and pinned tool versions.
function Get-RuntimeModule([string] $Profile) {
    $sdkRoot = "$root/sdk"
    $work = "$data/build/addons/runtimes/$Profile"
    $runtimeExports = "$data/exports/addons/runtimes"
    $module = "$runtimeExports/$Profile.wasm"
    $stamp = "$work/receipt.json"
    $inputs = @("$root/tools/windows/packages.psd1", "$PSScriptRoot/build.ps1")
    if ($Profile -eq 'dotnet') {
        $inputs += (Get-ChildItem -File -LiteralPath "$PSScriptRoot/dotnet", "$sdkRoot/runtimes/dotnet").FullName
    } else {
        $inputs += "$PSScriptRoot/scripts.ps1", "$sdkRoot/abi/abi.h"
        $inputs += (Get-ChildItem -File -LiteralPath "$sdkRoot/runtimes/$Profile" -Filter 'adapter.*').FullName
    }
    $key = ((Get-FileHash -LiteralPath ($inputs | Sort-Object)).Hash -join '')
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

function Confirm-MovementPackage([string] $Directory, [string] $LanguageId) {
    $expected = [ordered]@{
        'addon.toml' = @("id = `"movement-$LanguageId`"", 'version = "0.1.0"',
            "language = `"$LanguageId`"", 'shared = "shared/src"',
            'client = "client/profile.toml"', 'server = "server/profile.toml"')
        'client/profile.toml' = @('realm = "client"', 'module = "shared/src"')
        'server/profile.toml' = @('realm = "server"', 'module = "shared/src"')
        'tests/validation.toml' = @('suite = "movement-abi-v2"')
    }
    foreach ($file in $expected.Keys) {
        $lines = Get-Content -LiteralPath "$Directory/$file"
        if (($lines -join "`n") -cne ($expected[$file] -join "`n")) {
            throw "Unexpected movement fixture metadata in $Directory/$file"
        }
    }
    if (!(Test-Path -LiteralPath "$Directory/shared/src" -PathType Container)) {
        throw "Missing shared fixture sources in $Directory/shared/src"
    }
}

function Build-Addons {
    param([object[]] $Targets, [switch] $Verify, [switch] $Rebuild, [string] $BlockedBy)
    $worker = "$data/build/debug/wreckshop-worker.exe"
    $runtimes = @{}
    foreach ($target in $Targets) {
        $id = $target.Id
        $profile = $target.Profile
        $subject = "addons/$id/movement"
        $packageRoot = "$root/$subject"
        $runPaths = Get-RunPaths $subject
        $receipt = New-RunReceipt $subject $launcherInvocation
        $receipt.addon = "movement-$id"
        $receipt.version = '0.1.0'
        $receipt.language = $id
        $receipt.profile = $profile
        $receipt.abi = 2
        $receipt.suite = 'movement-abi-v2'
        $receipt.realm = 'shared'
        $receipt.counts = @{ fixtures = 0; passed = 0 }
        $receipt.skipped = @('client and server execution')
        if (!$Verify) { $receipt.skipped += 'shared worker fixture' }

        $work = "$data/build/$subject"
        $file = if ($profile -eq 'direct') { 'addon.wasm' } else { $target.File }
        $staged = "$work/$file"
        $destination = "$data/exports/$subject/$file"
        $compilerLog = $null
        try {
            if ($BlockedBy) {
                $receipt.result = 'blocked'
                $receipt.blockedBy = Get-RunRelativePath $runPaths.validation $BlockedBy
                $receipt.skipped += 'package build and shared worker fixture'
            } else {
                [void][IO.Directory]::CreateDirectory($runPaths.logs)
                $receipt.stage = 'metadata'
                $compilerLog = "$($runPaths.logs)/validation.log"
                "Checking $subject package metadata" | Set-Content -LiteralPath $compilerLog
                Confirm-MovementPackage $packageRoot $id
                $receipt.realmProfiles = @('client', 'server')
                'Validated the shared source path and client and server realm declarations.' |
                    Add-Content -LiteralPath $compilerLog
                $receipt.packageInputs = [ordered]@{}
                foreach ($inputFile in (Get-ChildItem -LiteralPath $packageRoot -Recurse -File | Sort-Object FullName)) {
                    $relativeInput = Get-RunRelativePath $packageRoot $inputFile.FullName
                    $receipt.packageInputs[$relativeInput] = (Get-FileHash -LiteralPath $inputFile.FullName).Hash
                }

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
                        if ($profile -eq 'dotnet') { Build-ManagedPayload $staged }
                        else { Build-ScriptPayload $id $staged }
                    }
                } finally { Pop-Location }

                $receipt.moduleSha256 = (Get-FileHash -LiteralPath $module).Hash
                $receipt.artifactSha256 = (Get-FileHash -LiteralPath $staged).Hash
                if ($Verify) {
                    $receipt.stage = 'worker'
                    $compilerLog = "$($runPaths.logs)/test.log"
                    'Running the shared movement ABI fixture in the worker.' |
                        Set-Content -LiteralPath $compilerLog
                    [void][IO.Directory]::CreateDirectory($runPaths.testing)
                    $fixtureArtifact = "$($runPaths.testing)/$file"
                    Copy-Item -LiteralPath $staged -Destination $fixtureArtifact
                    $fixtureArgs = if ($profile -eq 'direct') { @('--check-addon', $profile, $fixtureArtifact) }
                        else { @('--check-addon', $profile, $module, $fixtureArtifact) }
                    $receipt.counts.fixtures = 1
                    Invoke-Compiler $worker @fixtureArgs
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
