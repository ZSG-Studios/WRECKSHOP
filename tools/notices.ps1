#Requires -Version 7.2
# Regenerate the Rust and website notices from the lockfiles, offline.
# -Check writes nothing and fails when the committed notices differ, or when an engine
# revision or guest tool version written in them differs from its pin.
[CmdletBinding()]
param(
    [switch] $Check,
    # Folder holding tools/rust and cache/cargo from tools/windows/setup.ps1.
    [string] $Data,
    # Cargo home holding every crate in Cargo.lock, for all platforms and features.
    [string] $CargoHome,
    # Read-only selection for the registered coordinator.
    [string] $CaseId,
    [switch] $PassThru
)

$ErrorActionPreference = 'Stop'
if (!$Check -and ($PassThru -or $PSBoundParameters.ContainsKey('CaseId'))) {
    throw 'Notice case selection and structured results require -Check.'
}
if ($PSBoundParameters.ContainsKey('CaseId') -and !$CaseId) { throw 'An empty notice case is invalid.' }
$toolData = $Data
. "$PSScriptRoot/workspace.ps1"
. "$PSScriptRoot/windows/toolchain.ps1"
if ($toolData) {
    $data = $toolData
    $rust = "$data/tools/rust/$($pin.Version)-$($pin.Target)"
}
if (!$CargoHome) { $CargoHome = Join-Path $data 'cache/cargo' }
$noticesPath = Join-Path $root 'THIRD-PARTY-NOTICES.md'
$textsPath = Join-Path $root 'LICENSES/third-party/rust-crates.txt'

function Get-CachedCrates([string] $HomePath) {
    $cache = Join-Path $HomePath 'registry/cache'
    if (Test-Path -LiteralPath $cache) {
        foreach ($registry in Get-ChildItem -LiteralPath $cache -Directory) {
            foreach ($file in Get-ChildItem -LiteralPath $registry.FullName -Filter '*.crate' -File) {
                $file.Name
            }
        }
    }
}

# cargo stops at the first absent crate, so name all of them first.
function Assert-CratesCached {
    $lock = [IO.File]::ReadAllText((Join-Path $root 'Cargo.lock'))
    $pattern = 'name = "([^"]+)"\r?\nversion = "([^"]+)"\r?\nsource = "registry\+'
    $cached = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($name in Get-CachedCrates $CargoHome) { [void] $cached.Add($name) }
    $missing = foreach ($match in [regex]::Matches($lock, $pattern)) {
        $crate = "$($match.Groups[1].Value)-$($match.Groups[2].Value).crate"
        if (!$cached.Contains($crate)) { $crate }
    }
    if ($missing) {
        $missing | ForEach-Object { Write-Host "Missing crate: $_" }
        Write-Host "$(@($missing).Count) locked crates are not in $CargoHome. Run cargo fetch --locked with that CARGO_HOME."
        throw "Incomplete crate cache in $CargoHome."
    }
}

function Read-Cargo([string[]] $Arguments) {
    Invoke-InWorkspace {
        $env:CARGO_HOME = $CargoHome
        $output = Invoke-Cargo "$rust/bin/cargo.exe" ($Arguments + '--locked', '--offline')
        if ($LASTEXITCODE) {
            throw "cargo $($Arguments[0]) failed. Cargo.lock must match the manifests and every locked crate must be fetched."
        }
        $output
    }
}

# "name version" of each package the default Windows build compiles. cargo tree resolves
# features as a build does. cargo metadata also lists optional packages that stay off.
function Get-WindowsBuildKeys {
    $keys = [Collections.Generic.HashSet[string]]::new()
    $tree = Read-Cargo 'tree', '--workspace', '--target', $pin.Target, '--edges', 'normal,build',
        '--prefix', 'none', '--format', '{p}'
    foreach ($line in $tree) {
        if ($line -match '^(\S+) v(\S+)') { [void] $keys.Add("$($Matches[1]) $($Matches[2])") }
    }
    , $keys
}

# Packages reachable from the workspace members, without the members themselves.
function Get-ResolvedPackages($Metadata) {
    $nodes = @{}
    foreach ($node in $Metadata.resolve.nodes) { $nodes[$node.id] = $node }
    $packages = @{}
    foreach ($package in $Metadata.packages) { $packages[$package.id] = $package }
    $seen = [Collections.Generic.HashSet[string]]::new()
    $queue = [Collections.Generic.Stack[string]]::new()
    foreach ($id in $Metadata.workspace_members) { $queue.Push($id) }
    while ($queue.Count) {
        $id = $queue.Pop()
        if (!$seen.Add($id)) { continue }
        foreach ($dependency in $nodes[$id].deps) { $queue.Push($dependency.pkg) }
    }
    foreach ($id in $seen) {
        if ($Metadata.workspace_members -notcontains $id) { $packages[$id] }
    }
}

function Get-PackageSource($Package) {
    if ($Package.source -like 'registry+https://github.com/rust-lang/crates.io-index') { return 'crates.io' }
    if ($Package.source) { return $Package.source }
    $folder = Split-Path -Parent $Package.manifest_path
    [IO.Path]::GetRelativePath($root, $folder).Replace('\', '/')
}

function Get-SortedKeys($Table) {
    [string[]] $keys = @($Table.Keys)
    [Array]::Sort($keys, [StringComparer]::Ordinal)
    $keys
}

function Format-Groups($Groups, [string] $SourceHeading) {
    foreach ($license in Get-SortedKeys $Groups) {
        ''
        "### $license ($($Groups[$license].Count))"
        ''
        "| Name | Version | $SourceHeading |"
        '| --- | --- | --- |'
        foreach ($key in Get-SortedKeys $Groups[$license]) { $Groups[$license][$key] }
    }
}

function Add-Row($Groups, [string] $License, [string] $Name, [string] $Version, [string] $Source) {
    if (!$Groups.ContainsKey($License)) { $Groups[$License] = @{} }
    $Groups[$License]["$Name $Version $Source"] = "| $Name | $Version | $Source |"
}

function Get-RustList($Packages) {
    $groups = @{}
    foreach ($package in $Packages) {
        $license = $package.license
        if (!$license) {
            if (!$package.license_file) { throw "$($package.name) $($package.version) declares no license." }
            $license = 'Custom license file'
        }
        Add-Row $groups $license $package.name $package.version (Get-PackageSource $package)
    }
    "$($Packages.Count) packages."
    Format-Groups $groups 'Source'
}

# What the Windows build resolves today, then everything else the lockfile can bring in.
function Get-RustSections($Windows, $Other) {
    ''
    "### Used by the Windows build"
    ''
    "Default features on $($pin.Target)."
    ''
    (Get-RustList $Windows) -replace '^### ', '#### '
    ''
    '### Other platforms and optional features only'
    ''
    'Not part of the default Windows build. Linux, macOS, web, mobile and optional features bring these in.'
    ''
    (Get-RustList $Other) -replace '^### ', '#### '
}

# The license and notice files shipped inside each registry crate, each text once.
function Get-CrateTexts($Packages) {
    $texts = @{}
    $owners = @{}
    $without = [Collections.Generic.List[string]]::new()
    $sha = [Security.Cryptography.SHA256]::Create()
    foreach ($package in $Packages) {
        if (!$package.source) { continue }
        $folder = Split-Path -Parent $package.manifest_path
        # Bundled sources keep their terms in subfolders. Source files that only share a name do not count.
        $files = @(Get-ChildItem -LiteralPath $folder -File -Recurse | Where-Object {
                ($_.Name -match '^(LICEN[CS]E|COPYING|COPYRIGHT|NOTICE|UNLICENSE)' -or
                $_.Directory.Name -match '^LICEN[CS]ES?$') -and $_.Extension -notmatch '^\.(rs|c|h|cpp|py|go|png|jpg|svg)$'
            })
        if ($package.license_file) {
            $files += Get-Item -LiteralPath (Join-Path $folder $package.license_file)
        }
        $label = "$($package.name) $($package.version)"
        if (!($files | Where-Object DirectoryName -EQ $folder)) { $without.Add("$label ($($package.license))") }
        foreach ($file in $files) {
            $inside = [IO.Path]::GetRelativePath($folder, $file.FullName).Replace('\', '/')
            $text = [IO.File]::ReadAllText($file.FullName).Replace("`r`n", "`n").Trim()
            $hash = [Convert]::ToHexString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($text)))
            if (!$texts.ContainsKey($hash)) {
                $texts[$hash] = $text
                $owners[$hash] = [Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
            }
            [void] $owners[$hash].Add("$label ($inside)")
        }
    }
    $sha.Dispose()
    $without.Sort([StringComparer]::Ordinal)
    'License and notice texts copied from the locked crates.io packages.'
    'Generated by tools/notices.ps1. Do not edit.'
    ''
    "Packages that ship no license file at their top level ($($without.Count)):"
    $without
    $byFirstOwner = @{}
    foreach ($hash in $texts.Keys) { $byFirstOwner["$(@($owners[$hash])[0]) $hash"] = $hash }
    foreach ($key in Get-SortedKeys $byFirstOwner) {
        $hash = $byFirstOwner[$key]
        ''
        '=' * 78
        $owners[$hash]
        '-' * 78
        $texts[$hash]
    }
}

# One row for each name and version. A package bundled inside another has no URL of its own.
function Get-WebsiteList {
    $lock = Get-Content -LiteralPath (Join-Path $root 'website/package-lock.json') -Raw |
        ConvertFrom-Json -AsHashtable -Depth 64
    $packages = @{}
    foreach ($path in $lock.packages.Keys) {
        if (!$path) { continue }
        $entry = $lock.packages[$path]
        $name = $path -replace '^.*node_modules/', ''
        $key = "$name@$($entry.version)"
        if (!$packages.ContainsKey($key)) {
            $license = if ($entry.license) { $entry.license } else { 'No license in lockfile' }
            $packages[$key] = @{ Name = $name; Version = $entry.version; License = $license; Source = $null; Bundled = $false }
        }
        if ($entry.inBundle) {
            $packages[$key].Bundled = $true
        } else {
            $packages[$key].Source = if ($entry.resolved -like 'https://registry.npmjs.org/*') { 'npm' } else { "$($entry.resolved)" }
        }
    }
    $groups = @{}
    foreach ($package in $packages.Values) {
        $source = @($package.Source, $(if ($package.Bundled) { 'bundled in a parent package' })) -ne $null -ne '' -join ', '
        Add-Row $groups $package.License $package.Name $package.Version $source
    }
    "$($packages.Count) packages."
    Format-Groups $groups 'Source'
}

function Set-Block([string] $Document, [string] $Name, [string[]] $Lines) {
    $begin = "<!-- begin:$Name -->"
    $end = "<!-- end:$Name -->"
    $start = $Document.IndexOf($begin)
    $stop = $Document.IndexOf($end)
    if ($start -lt 0 -or $stop -lt $start) { throw "THIRD-PARTY-NOTICES.md lacks the $Name markers." }
    $Document.Substring(0, $start + $begin.Length) + "`n" + ($Lines -join "`n") + "`n" + $Document.Substring($stop)
}

# Preparation is shared by both Rust comparisons. Website and pin-only checks
# do not need a populated crate cache or an installed compiler.
if (!$Check -or !$CaseId -or $CaseId -cin 'rust-list','rust-texts') {
    Assert-CratesCached
    # --all-features covers every WRECKSHOP feature. No platform filter covers every target.
    $metadata = Read-Cargo 'metadata', '--format-version', '1', '--all-features'
    $packages = @(Get-ResolvedPackages ($metadata | ConvertFrom-Json -AsHashtable -Depth 64))
    if ($CaseId -cne 'rust-texts') {
        $built = Get-WindowsBuildKeys
        $windows = @($packages | Where-Object { $built.Contains("$($_.name) $($_.version)") })
        $other = @($packages | Where-Object { !$built.Contains("$($_.name) $($_.version)") })
    }
}
if ($Check) {
    $result = & "$PSScriptRoot/tests/suites/build-notices/compare.ps1" -CaseId $CaseId
    if ($PassThru) { $result }
    return
}

# Only direct regeneration reaches either write.
$current = [IO.File]::ReadAllText($noticesPath).Replace("`r`n", "`n")
$document = Set-Block $current 'rust' @(Get-RustSections $windows $other)
$document = Set-Block $document 'website' @(Get-WebsiteList)
$texts = (@(Get-CrateTexts $packages) -join "`n").Replace("`r`n", "`n") + "`n"
[IO.File]::WriteAllText($noticesPath, $document)
[void][IO.Directory]::CreateDirectory((Split-Path -Parent $textsPath))
[IO.File]::WriteAllText($textsPath, $texts)
Write-Host "Wrote $($packages.Count) Rust packages ($($windows.Count) Windows, $($other.Count) other) and the website list."
