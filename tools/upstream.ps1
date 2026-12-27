# List exact source pins. Fetch only when requested. Merges remain explicit Git operations.
param(
    [ValidateSet('bevy', 'bevy-replicon', 'bevy-steamworks', 'lightyear', 'rapier', 'wasmtime')]
    [string] $Project,
    [switch] $Fetch
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$sources = [ordered]@{
    bevy = @('engine/bevy', 'bevyengine/bevy', 'main')
    'bevy-steamworks' = @('engine/bevy_steamworks', 'HouraiTeahouse/bevy_steamworks', 'main')
    'bevy-replicon' = @('engine/bevy_replicon', 'simgine/bevy_replicon', 'master')
    lightyear = @('engine/lightyear', 'cBournhonesque/lightyear', 'main')
    rapier = @('engine/rapier', 'dimforge/rapier', 'master')
    wasmtime = @('engine/wasmtime', 'bytecodealliance/wasmtime', 'main')
}

function Invoke-SourceGit {
    & git -C $root @args
    if ($LASTEXITCODE) { throw "Git failed during $($args[0])" }
}

foreach ($name in $sources.Keys) {
    if ($Project -and $Project -ne $name) { continue }
    $path, $repository, $branch = $sources[$name]
    $remote = "upstream-$name"
    $url = "https://github.com/$repository.git"
    $record = Invoke-SourceGit log -1 "--grep=^git-subtree-dir: $path/*$" '--format=%b' HEAD
    if (!$record -and $name -eq 'wasmtime') {
        $record = Invoke-SourceGit log -1 '--grep=^git-subtree-dir: libraries/wasmtime/*$' '--format=%b' HEAD
    }
    $line = $record | Where-Object { $_ -match '^git-subtree-split: [a-f0-9]{40}$' }
    if (!$line) { throw "Missing subtree history for $path. Use a full WRECKSHOP clone." }
    $pin = $line.Split(' ')[1]

    if ($Fetch) {
        if ((Invoke-SourceGit remote) -notcontains $remote) {
            Invoke-SourceGit remote add --no-tags -t $branch $remote $url
        }
        if ((Invoke-SourceGit remote get-url $remote) -ne $url) {
            throw "Review the unexpected URL for $remote before fetching."
        }
        # The original split object is absent in a new clone of a squashed subtree.
        & git -C $root rev-parse --verify --quiet "$pin^{commit}" | Out-Null
        if ($LASTEXITCODE) {
            Invoke-SourceGit fetch --no-tags --no-recurse-submodules --depth=1 $remote $pin
        }
        Invoke-SourceGit fetch --no-tags --no-recurse-submodules $remote
    }

    $tip = & git -C $root rev-parse --verify --quiet "refs/remotes/$remote/$branch"
    $comparison = 'No tracking ref'
    if ($tip -eq $pin) {
        $comparison = 'Matches pin'
    } elseif ($tip) {
        $comparison = 'Different tip, ancestry unverified'
        & git -C $root rev-parse --verify --quiet "$pin^{commit}" | Out-Null
        if ($LASTEXITCODE -eq 0) {
            & git -C $root merge-base --is-ancestor $pin $tip
            if ($LASTEXITCODE -eq 0) {
                $comparison = 'Imported revision is behind'
            } elseif ($LASTEXITCODE -gt 1) {
                throw "Cannot compare revisions for $name"
            }
        }
    }
    [pscustomobject]@{
        Path = $path
        Pin = $pin
        Tracking = "$remote/$branch"
        Tip = $tip
        Comparison = $comparison
        RefSource = if ($Fetch) { 'Fetched' } else { 'Local cache' }
    }
}
