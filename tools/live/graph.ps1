#Requires -Version 7.2

# Parse a target-specific Cargo tree. Keep repeated edges for dependency origins.
function ConvertFrom-LiveCargoTree([string[]] $Lines) {
    $parents = [Collections.Generic.List[object]]::new()
    foreach ($line in $Lines) {
        # Cargo prints the proc-macro marker before the optional source path.
        if ($line -cnotmatch '^(?<depth>\d+)(?<name>[A-Za-z_][\w-]*) v(?<version>[^\s|]+)(?: \(proc-macro\))?(?: \((?!(?:proc-macro|\*)\))(?<path>[^()|\r\n]+)\))?\|(?<features>[A-Za-z0-9_.,+/-]*)(?<repeat> \(\*\))?$') {
            throw "Unreadable Cargo tree row: $line"
        }
        $depth = [int]$Matches.depth
        if ($depth -gt $parents.Count -or ($depth -eq 0 -and $parents.Count)) {
            throw "Unexpected Cargo tree depth: $line"
        }
        $row = [pscustomobject]@{
            Name = $Matches.name
            Version = $Matches.version
            Path = $Matches.path
            Features = @($Matches.features -csplit ',' | Where-Object { $_ })
            Parent = if ($depth) { $parents[$depth - 1] }
        }
        while ($parents.Count -gt $depth) { $parents.RemoveAt($parents.Count - 1) }
        $parents.Add($row)
        $row
    }
    if (!$parents.Count) { throw 'Cargo reported an empty role graph.' }
}

function Get-LiveForbiddenPackages([object[]] $Packages) {
    $Packages.Name | Where-Object {
        $_ -cmatch '^(?:bevy_render|bevy_winit|winit|bevy_audio|cpal|wgpu(?:[-_](?:core|hal)(?:[-_].*)?)?|gpui(?:[-_].*)?)$'
    } | Sort-Object -CaseSensitive -Unique
}

function Get-LiveRoleGraphProblems([string] $Root, [string] $Role, [object[]] $Packages) {
    if (!$Packages.Count -or $Packages[0].Name -cne 'wreckshop') {
        'Graph must start at wreckshop.'
        return
    }
    $otherRole = if ($Role -ceq 'server') { 'client' } else { 'server' }
    $required = [ordered]@{
        wreckshop = @($Role)
        bevy = @('std', 'multi_threaded', 'bevy_log', 'bevy_state')
        bevy_rapier2d = @('dim2')
        bevy_rapier3d = @('dim3')
        lightyear = @($Role, 'std', 'replication', 'prediction', 'interpolation', 'netcode', 'udp')
        bevy_replicon = @()
    }
    $origins = @{
        wreckshop = 'game'
        bevy = 'engine/bevy'
        bevy_rapier2d = 'engine/rapier/bindings/bevy_rapier/bevy_rapier2d'
        bevy_rapier3d = 'engine/rapier/bindings/bevy_rapier/bevy_rapier3d'
        lightyear = 'engine/lightyear/crates/core/lightyear'
        bevy_replicon = 'engine/bevy_replicon'
    }
    foreach ($name in $required.Keys) {
        $rows = @($Packages | Where-Object Name -CEQ $name)
        if (!$rows.Count) { "Missing required package $name."; continue }
        foreach ($feature in $required[$name]) {
            if (@($rows | Where-Object { $feature -cnotin $_.Features }).Count) {
                "$name lacks required feature $feature."
            }
        }
        if ($name -cin 'wreckshop', 'lightyear' -and @($rows | Where-Object { $otherRole -cin $_.Features }).Count) {
            "$name enables the opposite role $otherRole."
        }
    }
    foreach ($package in $Packages) {
        $name = $package.Name
        $expectedPath = $origins[$name]
        $path = if ($package.Path -and [IO.Path]::IsPathFullyQualified($package.Path)) {
            [IO.Path]::GetRelativePath($Root, $package.Path).Replace('\', '/')
        }
        if ($expectedPath) {
            if ($path -cne $expectedPath) { "$name must resolve from $expectedPath." }
        } elseif ($name -cmatch '^bevy_' -and $name -cne 'bevy_mikktspace') {
            if (!$path -or $path -cnotlike 'engine/bevy/crates/*') { "$name must resolve from vendored Bevy." }
        } elseif ($name -cmatch '^lightyear_') {
            if (!$path -or $path -cnotlike 'engine/lightyear/crates/*') { "$name must resolve from vendored Lightyear." }
        } elseif ($package.Path -and (!$path -or $path -cmatch '^(?:\.\.(?:/|$)|[A-Za-z]:|/)')) {
            "$name resolves outside the checkout."
        }
        if ($Role -ceq 'server' -and $name -cin 'bevy', 'bevy_rapier2d', 'bevy_rapier3d' -and
            'default' -cin $package.Features) {
            "$name enables default features on server."
        }
    }
}

function Test-LiveServerClosure([object[]] $Packages) {
    foreach ($name in Get-LiveForbiddenPackages $Packages) { "Forbidden server package $name." }
}

function Assert-LiveRoleGraphs([string] $Root, [string[]] $ServerLines, [string[]] $ClientLines) {
    $server = @(ConvertFrom-LiveCargoTree $ServerLines)
    $client = @(ConvertFrom-LiveCargoTree $ClientLines)
    $problems = @(
        Get-LiveRoleGraphProblems $Root server $server
        Get-LiveRoleGraphProblems $Root client $client
        Test-LiveServerClosure $server
    )
    $clientControl = @(Test-LiveServerClosure $client)
    if ('Forbidden server package bevy_render.' -cnotin $clientControl) { $problems += 'Client negative did not name bevy_render.' }
    if ($problems.Count) { throw ($problems -join [Environment]::NewLine) }
    $typeOnly = foreach ($row in $server | Where-Object { $_.Name -cin 'bevy_camera', 'bevy_light', 'bevy_window', 'wgpu-types' }) {
        "$($row.Name) v$($row.Version) via $($row.Parent.Name) v$($row.Parent.Version)"
    }
    [pscustomobject]@{ Server = $server; Client = $client; ClientControl = $clientControl; TypeOnly = @($typeOnly | Sort-Object -Unique) }
}

# Call from the same checkout as the separate role builds after toolchain readiness.
# Keep the raw observations and command identities in the outer recorder.
function Get-LiveRoleCargoTree {
    param(
        [Parameter(Mandatory)][ValidateSet('client', 'server')][string] $Role,
        [Parameter(Mandatory)][ValidatePattern('^[a-zA-Z0-9_][a-zA-Z0-9_-]*$')][string] $Target,
        [switch] $Offline
    )
    $arguments = @('tree', '--locked', '-p', 'wreckshop', '--target', $Target,
        '--edges', 'normal,build', '--prefix', 'depth', '--format', '{p}|{f}')
    if ($Offline) { $arguments += '--offline' }
    if ($Role -ceq 'server') { $arguments += '--no-default-features', '--features', 'server' }
    $lines = @(& "$PSScriptRoot/../cargo.ps1" @arguments)
    if ($LASTEXITCODE) { throw "$Role Cargo tree failed with exit $LASTEXITCODE." }
    if (!$lines.Count) { throw "$Role Cargo tree emitted no evidence." }
    $lines
}

# Digest observations must be bound to the exact built roles by the caller.
function Assert-LiveProtocolDigest([string] $ServerDigest, [string] $ClientDigest) {
    foreach ($digest in $ServerDigest, $ClientDigest) {
        if ($digest -notmatch '\A[0-9a-f]{64}\z') { throw 'Missing or invalid protocol SHA-256.' }
    }
    if ($ServerDigest -ine $ClientDigest) { throw 'Client and server protocol digests differ.' }
}
