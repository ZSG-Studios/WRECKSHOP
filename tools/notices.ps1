#Requires -Version 7.2
# Regenerate the Rust and website notices from the lockfiles, offline.
# -Check writes nothing and fails when the committed notices differ, or when an engine
# revision or guest tool version written in them differs from its pin.
param(
    [switch] $Check,
    # Folder holding tools/rust and cache/cargo from tools/windows/setup.ps1.
    [string] $Data,
    # Cargo home holding every crate in Cargo.lock, for all platforms and features.
    [string] $CargoHome
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (!$Data) { $Data = Join-Path $root '.data' }
if (!$CargoHome) { $CargoHome = Join-Path $Data 'cache/cargo' }
$pin = Import-PowerShellDataFile (Join-Path $PSScriptRoot 'windows/rust.psd1')
$noticesPath = Join-Path $root 'THIRD-PARTY-NOTICES.md'
$textsPath = Join-Path $root 'LICENSES/third-party/rust-crates.txt'

# cargo stops at the first absent crate, so name all of them first.
function Assert-CratesCached {
    $lock = [IO.File]::ReadAllText((Join-Path $root 'Cargo.lock'))
    $pattern = 'name = "([^"]+)"\r?\nversion = "([^"]+)"\r?\nsource = "registry\+'
    $cached = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $cache = Join-Path $CargoHome 'registry/cache'
    if (Test-Path -LiteralPath $cache) {
        foreach ($file in Get-ChildItem -Path (Join-Path $cache '*/*.crate')) { [void] $cached.Add($file.Name) }
    }
    $missing = foreach ($match in [regex]::Matches($lock, $pattern)) {
        $crate = "$($match.Groups[1].Value)-$($match.Groups[2].Value).crate"
        if (!$cached.Contains($crate)) { $crate }
    }
    if ($missing) {
        $missing | ForEach-Object { Write-Host "Missing crate: $_" }
        Write-Host "$(@($missing).Count) locked crates are not in $CargoHome. Run cargo fetch --locked with that CARGO_HOME."
        exit 1
    }
}

function Invoke-Cargo([string[]] $Arguments) {
    $bin = Join-Path $Data "tools/rust/$($pin.Version)-$($pin.Target)/bin"
    $environment = @{ CARGO_HOME = $CargoHome; RUSTC = Join-Path $bin 'rustc.exe' }
    $previous = @{}
    Push-Location -LiteralPath $root
    try {
        foreach ($name in $environment.Keys) {
            $previous[$name] = [Environment]::GetEnvironmentVariable($name)
            [Environment]::SetEnvironmentVariable($name, $environment[$name], 'Process')
        }
        $output = & (Join-Path $bin 'cargo.exe') @Arguments --locked --offline
        if ($LASTEXITCODE) {
            throw "cargo $($Arguments[0]) failed. Cargo.lock must match the manifests and every locked crate must be fetched."
        }
        $output
    } finally {
        foreach ($name in $previous.Keys) {
            [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process')
        }
        Pop-Location
    }
}

# "name version" of each package the default Windows build compiles. cargo tree resolves
# features as a build does. cargo metadata also lists optional packages that stay off.
function Get-WindowsBuildKeys {
    $keys = [Collections.Generic.HashSet[string]]::new()
    $tree = Invoke-Cargo 'tree', '--workspace', '--target', $pin.Target, '--edges', 'normal,build',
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

# Hand-written revisions and versions, compared with the pins they describe.
function Get-PinMismatches([string] $Document) {
    $text = $Document -replace '(?s)<!-- begin:(\w+) -->.*?<!-- end:\1 -->', ''
    foreach ($source in & (Join-Path $PSScriptRoot 'upstream.ps1')) {
        $row = [regex]::Match($text, '(?m)^\| `' + [regex]::Escape($source.Path) + '` \|.*$').Value
        $revisions = [regex]::Matches($row, '\b[0-9a-f]{40}\b').Value
        if ("$revisions" -cne $source.Pin) { "$($source.Path): notices say '$revisions', the pin is $($source.Pin)" }
    }

    $catalog = Import-PowerShellDataFile (Join-Path $PSScriptRoot 'windows/packages.psd1')
    # How the notices name each catalog entry. Every entry needs a line here.
    $labels = @{
        xmake = 'Xmake'; zig = 'Zig'; odin = 'Odin'; wasi = 'WASI SDK'; node = 'Node\.js'; dotnet = '\.NET SDK'
        monowasi = 'Mono WASI'; monosdk = 'Mono WASI'; monotargets = 'Mono WASI'; luauc = '`luau-compile`'
        luau = 'Luau'; quickjs = 'QuickJS'; asc = 'asc'; binaryen = 'Binaryen'; long = 'long'; ts = 'TypeScript'; c3 = 'c3c'
    }
    $expected = @{ Rust = $pin.Version }
    foreach ($key in $catalog.Keys) {
        if (!$labels.ContainsKey($key)) { "packages.psd1 entry '$key' has no name in tools/notices.ps1"; continue }
        # binaryen and long sit inside the asc folder, so their versions come from the file name.
        $version = if ($key -in 'binaryen', 'long') {
            [regex]::Match($catalog[$key].Url, '-(\d+(\.\d+)*)[^/]*\.tgz$').Groups[1].Value
        } else { $catalog[$key].Directory.Split('/')[1] }
        # The notices give only Binaryen's major version.
        if ($key -eq 'binaryen') { $version = $version.Split('.')[0] }
        $expected[$labels[$key]] = $version
    }
    $flat = $text -replace '\s+', ' '
    foreach ($label in $expected.Keys) {
        $found = [regex]::Matches($flat, "(?<![\w-])$label (\d[\w.-]*|dev-[\w.-]+)") |
            ForEach-Object { $_.Groups[1].Value.TrimEnd('.') }
        if (!$found) { "$($label -replace '\\'): the notices give no version, the pin is $($expected[$label])" }
        foreach ($version in $found | Where-Object { $_ -cne $expected[$label] } | Select-Object -Unique) {
            "$($label -replace '\\'): notices say $version, the pin is $($expected[$label])"
        }
    }
    # The license texts for the built website must follow the website lockfile.
    $lock = Get-Content (Join-Path $PSScriptRoot '../website/package-lock.json') -Raw | ConvertFrom-Json -AsHashtable
    $bundle = Get-Content (Join-Path $PSScriptRoot '../LICENSES/third-party/website-bundle.txt') -Raw
    $heads = [regex]::Matches($bundle, '(?m)^npm (\S+) (\S+) \(.*\), locked in website/package-lock\.json\r?$')
    if (!$heads.Count) { 'website-bundle.txt names no locked package' }
    foreach ($head in $heads) {
        $name, $version = $head.Groups[1].Value, $head.Groups[2].Value
        $locked = $lock.packages["node_modules/$name"].version
        if ($locked -cne $version) { "website-bundle.txt: $name is $version, the lockfile has $locked" }
    }
}

function Set-Block([string] $Document, [string] $Name, [string[]] $Lines) {
    $begin = "<!-- begin:$Name -->"
    $end = "<!-- end:$Name -->"
    $start = $Document.IndexOf($begin)
    $stop = $Document.IndexOf($end)
    if ($start -lt 0 -or $stop -lt $start) { throw "THIRD-PARTY-NOTICES.md lacks the $Name markers." }
    $Document.Substring(0, $start + $begin.Length) + "`n" + ($Lines -join "`n") + "`n" + $Document.Substring($stop)
}

Assert-CratesCached
# --all-features covers every WRECKSHOP feature. No platform filter covers every target.
$metadata = Invoke-Cargo 'metadata', '--format-version', '1', '--all-features'
$packages = @(Get-ResolvedPackages ($metadata | ConvertFrom-Json -AsHashtable -Depth 64))
$built = Get-WindowsBuildKeys
$windows = @($packages | Where-Object { $built.Contains("$($_.name) $($_.version)") })
$other = @($packages | Where-Object { !$built.Contains("$($_.name) $($_.version)") })
$current = [IO.File]::ReadAllText($noticesPath).Replace("`r`n", "`n")
$document = Set-Block $current 'rust' @(Get-RustSections $windows $other)
$document = Set-Block $document 'website' @(Get-WebsiteList)
$texts = (@(Get-CrateTexts $packages) -join "`n").Replace("`r`n", "`n") + "`n"

if (!$Check) {
    [IO.File]::WriteAllText($noticesPath, $document)
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $textsPath))
    [IO.File]::WriteAllText($textsPath, $texts)
    Write-Host "Wrote $($packages.Count) Rust packages ($($windows.Count) Windows, $($other.Count) other) and the website list."
    exit 0
}

$stale = @()
$committedTexts = if (Test-Path -LiteralPath $textsPath) {
    [IO.File]::ReadAllText($textsPath).Replace("`r`n", "`n")
} else { '' }
foreach ($pair in @(
        @('THIRD-PARTY-NOTICES.md', $current, $document),
        @('LICENSES/third-party/rust-crates.txt', $committedTexts, $texts))) {
    $name, $have, $want = $pair
    if ($have -ceq $want) { continue }
    $stale += $name
    Compare-Object ($have -split "`n") ($want -split "`n") -CaseSensitive |
        Select-Object -First 20 |
        ForEach-Object { Write-Host "$name $($_.SideIndicator) $($_.InputObject)" }
}
$mismatches = @(Get-PinMismatches $current)
$mismatches | ForEach-Object { Write-Host $_ }
if ($stale) { Write-Host "Out of date: $($stale -join ', '). Run tools/notices.ps1." }
if ($mismatches) { Write-Host 'Correct the revisions and versions in THIRD-PARTY-NOTICES.md by hand.' }
if ($stale -or $mismatches) { exit 1 }
Write-Host "Notices match the lockfiles and pins ($($packages.Count) Rust packages)."
