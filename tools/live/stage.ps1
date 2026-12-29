#Requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string] $RunDirectory,
    [Parameter(Mandatory)][ValidatePattern('\A[0-9a-fA-F]{64}\z')][string] $GuestSha256,
    [string] $TrialMode
)

$ErrorActionPreference = 'Stop'
if (Test-Path Env:WRECKSHOP_VALIDATION_SLOT) {
    throw 'The live stage uses primary role binaries and exports. Launch without a validation slot.'
}
$workspace = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '../..')).FullName
$data = Join-Path $workspace '.data'
$subjectRoot = Join-Path $data 'testing/experiences/movement/multiplayer'
$runPath = [IO.Path]::GetFullPath($RunDirectory, $workspace)
$runName = Split-Path -Leaf $runPath
if ((Split-Path -Parent $runPath) -ne $subjectRoot -or
    $runName -cnotmatch '\A\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}(?:_\d{2,})?(?:-[a-z0-9]+(?:-[a-z0-9]+)*)?\z' -or
    !(Test-Path -LiteralPath $runPath -PathType Container)) {
    throw 'Supply an existing owned multiplayer run directory under .data/testing.'
}

$stagePath = Join-Path $runPath 'stage'
if (Test-Path -LiteralPath $stagePath) {
    throw "Stage already exists for $runName."
}

# Use the paths published by build-client and build-server. The runner starts
# these same Windows binaries from the chosen staged project directory.
$trialRoute = $null
if ($PSBoundParameters.ContainsKey('TrialMode')) {
    . (Join-Path $PSScriptRoot 'trial-stage.ps1')
    $trialRoute = Get-LiveTrialRoute (Join-Path $data 'build') $TrialMode $runName
    $programPaths = $trialRoute.Programs
} else {
    . (Join-Path $PSScriptRoot 'roles.ps1')
    $rolePaths = Get-LiveRolePaths
    $programPaths = [ordered]@{
        client = $rolePaths.Client
        server = $rolePaths.Server
        worker = $rolePaths.ServerWorker
    }
}
$programs = foreach ($role in $programPaths.Keys) {
    $path = $programPaths[$role]
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Missing built $role artifact: $path"
    }
    $inputFile = [IO.File]::Open($path, 'Open', 'Read', 'Read')
    try {
        if (!$inputFile.Length) { throw "Empty built $role artifact: $path" }
        [ordered]@{
            role = $role
            workspacePath = [IO.Path]::GetRelativePath($workspace, $path).Replace('\', '/')
            length = $inputFile.Length
            sha256 = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($inputFile))
        }
    } finally {
        $inputFile.Dispose()
    }
}

$profileFiles = @('experience.toml', 'shared/profile.toml', 'client/profile.toml', 'server/profile.toml')
$blankFiles = @($profileFiles | ForEach-Object { "experiences/blank/$_" })
$movementFiles = @($profileFiles | ForEach-Object { "experiences/movement/$_" })
$movementFiles += @(
    'addons/rust/movement/addon.toml'
    'addons/rust/movement/client/profile.toml'
    'addons/rust/movement/server/profile.toml'
)
$module = '.data/exports/addons/rust/movement/addon.wasm'

# Capture only repository fixtures and the independently verified guest
# export. A module digest mismatch stops before any stage is written.
$inputs = @{}
foreach ($relative in $blankFiles + $movementFiles + $module) {
    $path = Join-Path $workspace $relative
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Missing staging input: $relative"
    }
    $bytes = [IO.File]::ReadAllBytes($path)
    if (!$bytes.Length) { throw "Empty staging input: $relative" }
    $inputs[$relative] = [pscustomobject]@{
        Bytes = $bytes
        Sha256 = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
    }
}
if ($inputs[$module].Sha256 -cne $GuestSha256.ToUpperInvariant()) {
    throw 'Primary Rust movement export does not match the verified guest SHA-256.'
}

# The movement root also carries the blank definitions for the client's
# in-process Blank-to-Begin transition. Only the separate blank root is the
# guest-free installation control.
$projects = [ordered]@{
    blank = $blankFiles
    movement = $blankFiles + $movementFiles + $module
}
$pending = Join-Path $runPath "stage-pending-$([Guid]::NewGuid().ToString('N'))"
[void][IO.Directory]::CreateDirectory($pending)
$copies = foreach ($project in $projects.Keys) {
    foreach ($relative in $projects[$project]) {
        $staged = "$project/$relative"
        $destination = Join-Path $pending $staged
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $destination))
        $stagedInput = $inputs[$relative]
        [IO.File]::WriteAllBytes($destination, $stagedInput.Bytes)
        [ordered]@{
            path = $staged
            workspacePath = $relative
            length = $stagedInput.Bytes.Length
            sha256 = $stagedInput.Sha256
        }
    }
}
$manifest = [ordered]@{
    schema = 1
    subject = 'experiences/movement/multiplayer'
    run = $runName
    projectRoots = [ordered]@{ blank = 'blank'; movement = 'movement' }
    roleTarget = 'windows-x64'
    programs = @($programs)
    files = @($copies)
}
if ($trialRoute) { $manifest.Add('trial', (Get-LiveTrialStageFields $trialRoute)) }
$manifestName = 'stage.json'
[IO.File]::WriteAllText((Join-Path $pending $manifestName), ($manifest | ConvertTo-Json -Depth 5) + "`n")
[IO.Directory]::Move($pending, $stagePath)

[pscustomobject]@{
    StageDirectory = $stagePath
    BlankRoot = Join-Path $stagePath 'blank'
    MovementRoot = Join-Path $stagePath 'movement'
    Client = $programPaths.client
    Server = $programPaths.server
    Worker = $programPaths.worker
    Manifest = Join-Path $stagePath $manifestName
}

