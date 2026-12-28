# Uses the workspace tool paths and Cargo invocation checks from the launcher.
function Get-LiveRolePaths {
    $buildRoot = Join-Path $data 'build'
    $liveRoot = Join-Path $buildRoot 'live'
    [ordered]@{
        BuildRoot = $buildRoot
        Client = Join-Path $liveRoot 'client/wreckshop.exe'
        IncompatibleClient = Join-Path $liveRoot 'client/wreckshop-client-incompatible.exe'
        Server = Join-Path $liveRoot 'server/wreckshop.exe'
        ServerWorker = Join-Path $liveRoot 'server/wreckshop-worker.exe'
        ServerTarget = Join-Path $liveRoot 'server-target'
        Worker = Join-Path $buildRoot 'debug/wreckshop-worker.exe'
        Packer = Join-Path $buildRoot 'debug/wreckshop-dotnet-pack.exe'
    }
}

function Assert-LiveRoleTarget {
    Assert-RecordedCompiler
    $version = @(& "$rust/bin/rustc.exe" -vV)
    if ($LASTEXITCODE -or @($version -cmatch '^host: ').Count -ne 1 -or "host: $($pin.Target)" -cnotin $version) {
        throw "The pinned Rust host must match the role graph target $($pin.Target)."
    }
}

function Publish-LiveProgram([string] $Source, [string] $Destination) {
    if (!(Test-Path -LiteralPath $Source -PathType Leaf)) { throw "Cargo did not produce $Source." }
    if ((Test-Path -LiteralPath $Destination -PathType Leaf) -and
        (Get-FileHash -LiteralPath $Destination).Hash -ceq (Get-FileHash -LiteralPath $Source).Hash) { return }
    $folder = Split-Path -Parent $Destination
    [void][IO.Directory]::CreateDirectory($folder)
    $staged = Join-Path $folder "$([Guid]::NewGuid().ToString('N')).tmp"
    try {
        [IO.File]::Copy($Source, $staged)
        [IO.File]::Move($staged, $Destination, $true)
    } finally {
        if ([IO.File]::Exists($staged)) { [IO.File]::Delete($staged) }
    }
}

function Invoke-LiveRoleBuild([ValidateSet('client','server')][string] $Role, [switch] $Offline) {
    $rolePaths = Get-LiveRolePaths
    $cargo = "$rust/bin/cargo.exe"
    $flags = @('build', '--locked')
    if ($Offline) { $flags += '--offline' }

    Invoke-InWorkspace {
        # Cargo's host layout lets the client reuse the established primary artifacts.
        Assert-LiveRoleTarget
        if ($Role -eq 'client') {
            Invoke-Cargo $cargo ($flags + @('-p', 'wreckshop'))
            if ($LASTEXITCODE) { throw "Client build exited $LASTEXITCODE." }
            Publish-LiveProgram (Join-Path $rolePaths.BuildRoot 'debug/wreckshop.exe') $rolePaths.Client
            Get-FileHash -LiteralPath $rolePaths.Client
            return
        }

        # Match prepare-csharp and check-addon's separate package feature sets.
        foreach ($package in 'wreckshop-worker', 'wreckshop-dotnet-pack') {
            Invoke-Cargo $cargo ($flags + @('-p', $package))
            if ($LASTEXITCODE) { throw "$package build exited $LASTEXITCODE." }
        }
        if (!(Test-Path -LiteralPath $rolePaths.Packer -PathType Leaf)) { throw 'Cargo did not produce wreckshop-dotnet-pack.' }

        # Keep server outputs separate while Cargo can reuse compatible intermediate units.
        $previousBuildDir = [Environment]::GetEnvironmentVariable('CARGO_BUILD_BUILD_DIR', 'Process')
        try {
            $env:CARGO_BUILD_BUILD_DIR = $rolePaths.BuildRoot
            Invoke-Cargo $cargo ($flags + @('-p', 'wreckshop', '--no-default-features', '--features', 'server',
                '--target-dir', $rolePaths.ServerTarget))
            if ($LASTEXITCODE) { throw "Server build exited $LASTEXITCODE." }
        } finally {
            [Environment]::SetEnvironmentVariable('CARGO_BUILD_BUILD_DIR', ($previousBuildDir ?? [NullString]::Value), 'Process')
        }
        $serverProgram = Join-Path $rolePaths.ServerTarget 'debug/wreckshop.exe'
        foreach ($artifact in $rolePaths.Worker, $serverProgram) {
            if (!(Test-Path -LiteralPath $artifact -PathType Leaf)) { throw "Cargo did not produce $artifact." }
        }
        Publish-LiveProgram $rolePaths.Worker $rolePaths.ServerWorker
        Publish-LiveProgram $serverProgram $rolePaths.Server
        Get-FileHash -LiteralPath $rolePaths.Server, $rolePaths.ServerWorker, $rolePaths.Packer
    }
}

function Invoke-IncompatibleLiveClientBuild {
    $rolePaths = Get-LiveRolePaths
    $primary = Join-Path $rolePaths.BuildRoot 'debug/wreckshop.exe'
    $cargo = "$rust/bin/cargo.exe"
    $flags = @('build', '--locked', '--offline', '--jobs', '4', '-p', 'wreckshop')
    if (!(Test-Path -LiteralPath $rolePaths.Client -PathType Leaf)) {
        throw 'Run build-client first so a published normal client is available for recovery.'
    }
    $normalHash = (Get-FileHash -LiteralPath $rolePaths.Client).Hash
    $staged = Join-Path $data "tmp/incompatible-client-$([Guid]::NewGuid().ToString('N')).exe"

    Invoke-InWorkspace {
        Assert-LiveRoleTarget
        $candidateHash = $null
        try {
            try {
                Invoke-Cargo $cargo ($flags + @('--no-default-features', '--features', 'test-incompatible-client'))
                if ($LASTEXITCODE) { throw "Incompatible client build exited $LASTEXITCODE." }
                $candidateHash = (Get-FileHash -LiteralPath $primary).Hash
                if ($candidateHash -ceq $normalHash) { throw 'Incompatible candidate matches the published normal client.' }
                [IO.File]::Copy($primary, $staged)
                if ((Get-FileHash -LiteralPath $staged).Hash -cne $candidateHash) {
                    throw 'Staged incompatible candidate differs from the Cargo output.'
                }
            } catch {
                Write-Warning "Incompatible candidate failed: $($_.Exception.Message)"
                throw
            } finally {
                # Cargo uses the same top-level executable name for both feature sets.
                try {
                    Invoke-Cargo $cargo $flags
                    if ($LASTEXITCODE) { throw "Normal client restore build exited $LASTEXITCODE." }
                    if ((Get-FileHash -LiteralPath $primary).Hash -ceq $candidateHash) {
                        throw 'Primary debug executable still matches the incompatible candidate.'
                    }
                } catch {
                    if ((Get-FileHash -LiteralPath $rolePaths.Client).Hash -cne $normalHash) {
                        throw 'Published normal client changed; the original bytes are unavailable for recovery.'
                    }
                    Publish-LiveProgram $rolePaths.Client $primary
                    if ((Get-FileHash -LiteralPath $primary).Hash -cne $normalHash) {
                        throw 'Primary debug recovery does not match the published normal client.'
                    }
                    Write-Warning 'Recovered the prior normal client bytes in primary debug after the restore build failed.'
                    throw
                }
                if ((Get-FileHash -LiteralPath $rolePaths.Client).Hash -cne $normalHash) {
                    throw 'Published normal client changed during the fixture build.'
                }
            }

            Publish-LiveProgram $staged $rolePaths.IncompatibleClient
            $published = Get-FileHash -LiteralPath $rolePaths.IncompatibleClient
            if ($published.Hash -cne $candidateHash) { throw 'Published incompatible candidate hash differs.' }
            $published
        } finally {
            if ([IO.File]::Exists($staged)) { [IO.File]::Delete($staged) }
        }
    }
}

function Invoke-LiveRolePlay([ValidateSet('client','server')][string] $Role, [string] $Experience,
    [string] $Address, [string] $SessionPath) {
    $rolePaths = Get-LiveRolePaths
    $program = if ($Role -eq 'client') { $rolePaths.Client } else { $rolePaths.Server }
    if (!(Test-Path -LiteralPath $program -PathType Leaf)) { throw "Run build-$Role first." }
    if ($Role -eq 'server' -and !(Test-Path -LiteralPath $rolePaths.ServerWorker -PathType Leaf)) {
        throw 'Run build-server first to prepare its worker.'
    }
    $action = if ($Role -eq 'client') { '--join' } else { '--host' }
    # Resolve caller-relative paths before the workspace wrapper switches to the repository root.
    $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($SessionPath)
    Invoke-InWorkspace {
        & $program $action $Experience $Address $fullPath
    }
}
