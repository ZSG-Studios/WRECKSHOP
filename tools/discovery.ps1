#Requires -Version 7.2
# Reads what the checkout declares and compares it with tools/tests/expected.psd1.
# Package and experience IDs come from manifests, never from folder names.

function Get-Inventory([string] $Path = "$PSScriptRoot/tests/expected.psd1") {
    return Import-PowerShellDataFile -LiteralPath $Path
}

# Flat manifests only: comments, `key = "text"` and `key = ["a"]`. Anything else is an error.
function Read-Manifest([string] $Root, [string] $Path) {
    if (!(Test-Path -LiteralPath "$Root/$Path" -PathType Leaf)) { throw "inventory: missing input $Path" }
    $values = @{}
    foreach ($line in Get-Content -LiteralPath "$Root/$Path") {
        if ($line -match '^\s*(#.*)?$') { continue }
        if ($line -cmatch '^([a-z_]+) = "([^"\\]*)"\s*$') {
            $key = $Matches[1]
            $value = $Matches[2]
        } elseif ($line -cmatch '^([a-z_]+) = \[((?:\s*"[^"\\]*"\s*,?)*)\]\s*$') {
            $key = $Matches[1]
            $value = [string[]]@([regex]::Matches($Matches[2], '"([^"]*)"') | ForEach-Object { $_.Groups[1].Value })
        } else { throw "inventory: unreadable line in ${Path}: $line" }
        if ($values.ContainsKey($key)) { throw "inventory: duplicate key $key in $Path" }
        $values[$key] = $value
    }
    return $values
}

# Exact field set and values. List order matters.
function Compare-Manifest([string] $Root, [string] $Path, [hashtable] $Expected) {
    try { $actual = Read-Manifest $Root $Path } catch { return $_.Exception.Message }
    foreach ($key in (@($actual.Keys) + @($Expected.Keys) | Sort-Object -Unique)) {
        if (!$actual.ContainsKey($key) -or !$Expected.ContainsKey($key) -or
            (@($actual[$key]) -join "`n") -cne (@($Expected[$key]) -join "`n") -or
            ($actual[$key] -is [array]) -ne ($Expected[$key] -is [array])) {
            "inventory: mismatch ${Path}: $key"
        }
    }
}

function Test-Package([string] $Root, [hashtable] $Record, [hashtable] $Inventory) {
    $path = $Record.Path
    Compare-Manifest $Root "$path/addon.toml" @{
        id = $Record.Id; version = $Record.Version; language = $Record.Language; shared = $Record.Shared
        client = 'client/profile.toml'; server = 'server/profile.toml'
    }
    foreach ($realm in 'client', 'server') {
        Compare-Manifest $Root "$path/$realm/profile.toml" @{ realm = $realm; module = $Record.Shared }
    }
    $suiteFile = "$path/tests/validation.toml"
    try {
        $suite = (Read-Manifest $Root $suiteFile).suite
        if (!($Inventory.Suites | Where-Object { $_.Id -ceq $suite -and $_.State -eq 'current' })) {
            "inventory: unknown suite $suite in $suiteFile"
        } elseif ($suite -cne $Record.Suite) { "inventory: mismatch ${suiteFile}: suite" }
    } catch { $_.Exception.Message }
    foreach ($source in $Record.Sources) {
        $file = "$path/$($Record.Shared)/$source"
        if (!(Test-Path -LiteralPath "$Root/$file" -PathType Leaf)) { "inventory: missing input $file" }
    }
}

function Test-Experience([string] $Root, [hashtable] $Record) {
    $path = $Record.Path
    Compare-Manifest $Root "$path/experience.toml" @{
        id = $Record.Id; version = $Record.Version; game_mode = $Record.GameMode; addons = [string[]]$Record.Addons
    }
    Compare-Manifest $Root "$path/shared/profile.toml" @{ game_mode = $Record.GameMode }
    Compare-Manifest $Root "$path/client/profile.toml" @{ realm = 'client'; addons = [string[]]$Record.Client }
    Compare-Manifest $Root "$path/server/profile.toml" @{ realm = 'server'; addons = [string[]]$Record.Server }
}

function Get-WorkspaceList([string] $Manifest, [string] $Name) {
    $match = [regex]::Match($Manifest, "(?ms)^\[workspace\]\s*$.*?^$Name\s*=\s*\[(.*?)\]")
    if (!$match.Success) { throw "inventory: missing input Cargo.toml [workspace] $Name" }
    [regex]::Matches($match.Groups[1].Value, '"([^"]+)"') | ForEach-Object { $_.Groups[1].Value }
}

# Package folders sit at addons/<language>/<type>, experiences at experiences/<id>.
function Get-PackageFolders([string] $Root, [string] $Top, [int] $Depth, [string] $Manifest) {
    $folders = @(Get-ChildItem -LiteralPath "$Root/$Top" -Directory -ErrorAction SilentlyContinue)
    if ($Depth -eq 2) { $folders = @($folders | ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Directory }) }
    foreach ($folder in $folders | Sort-Object FullName) {
        $path = [IO.Path]::GetRelativePath($Root, $folder.FullName).Replace('\', '/')
        $id = $null
        $errorText = $null
        try { $id = (Read-Manifest $Root "$path/$Manifest").id } catch { $errorText = $_.Exception.Message }
        [pscustomobject]@{ Id = $id; Path = $path; Error = $errorText }
    }
}

function Compare-Set([string] $Kind, [object[]] $Records, [object[]] $Found) {
    $current = @($Records | Where-Object State -eq 'current')
    foreach ($item in $Found) {
        if ($item.Error) { $item.Error; continue }
        if (!($current | Where-Object { $_.Id -ceq $item.Id -and $_.Path -ceq $item.Path })) {
            "inventory: unexpected $Kind $($item.Id) at $($item.Path)"
        }
    }
    foreach ($record in $current) {
        if (!($Found | Where-Object { $_.Id -ceq $record.Id -and $_.Path -ceq $record.Path })) {
            "inventory: missing $Kind $($record.Id) at $($record.Path)"
        }
    }
    foreach ($group in $Found | Where-Object Id | Group-Object Id -CaseSensitive | Where-Object Count -gt 1) {
        "inventory: duplicate $Kind $($group.Name)"
    }
}

# Returns every disagreement. An empty result means the checkout matches the inventory.
function Compare-Inventory([string] $Root, [hashtable] $Inventory) {
    $Root = [IO.Path]::GetFullPath($Root)

    foreach ($suite in $Inventory.Suites) {
        $cases = @($suite.Cases) + @($suite.Pass) + @($suite.Refused) + @($suite.Control) | Where-Object { $_ }
        foreach ($group in $cases | Group-Object -CaseSensitive | Where-Object Count -gt 1) {
            "inventory: duplicate case $($suite.Id)/$($group.Name)"
        }
    }

    $manifest = Get-Content -LiteralPath "$Root/Cargo.toml" -Raw
    $members = @(Get-WorkspaceList $manifest 'members')
    $expected = @($Inventory.Members | Where-Object State -eq 'current')
    foreach ($member in $members) {
        if ($member -cnotin $expected.Path) { "inventory: unexpected member $member" }
    }
    foreach ($group in $members | Group-Object -CaseSensitive | Where-Object Count -gt 1) {
        "inventory: duplicate member $($group.Name)"
    }
    foreach ($record in $expected) {
        if ($record.Path -cnotin $members) { "inventory: missing member $($record.Path)"; continue }
        $file = "$Root/$($record.Path)/Cargo.toml"
        if (!(Test-Path -LiteralPath $file -PathType Leaf)) {
            "inventory: missing input $($record.Path)/Cargo.toml"
        } elseif ((Get-Content -LiteralPath $file -Raw) -cnotmatch "(?m)^name\s*=\s*`"$([regex]::Escape($record.Name))`"") {
            "inventory: mismatch $($record.Path)/Cargo.toml: name"
        }
    }
    $excluded = @(Get-WorkspaceList $manifest 'exclude')
    if ((($excluded | Sort-Object) -join "`n") -cne (($Inventory.Excluded | Sort-Object) -join "`n")) {
        'inventory: mismatch Cargo.toml: exclude'
    }

    $packageFolders = @(Get-PackageFolders $Root 'addons' 2 'addon.toml')
    Compare-Set 'package' $Inventory.Packages $packageFolders
    foreach ($record in $Inventory.Packages | Where-Object State -eq 'current') {
        if ($packageFolders.Path -ccontains $record.Path) { Test-Package $Root $record $Inventory }
    }

    $experienceFolders = @(Get-PackageFolders $Root 'experiences' 1 'experience.toml')
    Compare-Set 'experience' $Inventory.Experiences $experienceFolders
    foreach ($record in $Inventory.Experiences | Where-Object State -eq 'current') {
        if ($experienceFolders.Path -ccontains $record.Path) { Test-Experience $Root $record }
    }
}

# Every expected key exactly once. Used for matrix children, script cases and Cargo test names.
function Compare-Cases([string[]] $Expected, [string[]] $Executed) {
    if (!$Executed.Count) { return 'results: no cases executed' }
    foreach ($group in $Executed | Group-Object -CaseSensitive) {
        if ($group.Name -cnotin $Expected) { "results: unexpected case $($group.Name)" }
        elseif ($group.Count -gt @($Expected -ceq $group.Name).Count) { "results: duplicate case $($group.Name)" }
    }
    foreach ($case in $Expected) {
        if ($case -cnotin $Executed) { "results: missing case $case" }
    }
}

# Path-to-hash map of the files and folders a result depends on.
function Get-InputHashes([string] $Root, [string[]] $Paths) {
    $Root = [IO.Path]::GetFullPath($Root)
    $hashes = [ordered]@{}
    foreach ($path in $Paths | Sort-Object -Unique) {
        if (!(Test-Path -LiteralPath "$Root/$path")) { throw "inventory: missing input $path" }
        foreach ($file in Get-ChildItem -LiteralPath "$Root/$path" -File -Recurse -Force | Sort-Object FullName) {
            $name = [IO.Path]::GetRelativePath($Root, $file.FullName).Replace('\', '/')
            $hashes[$name] = (Get-FileHash -LiteralPath $file.FullName).Hash
        }
    }
    return $hashes
}

# 'current', or 'stale: <path>' for the first changed, removed or added input. Never edits a receipt.
function Get-ResultState([string] $Root, [Collections.IDictionary] $Inputs, [string[]] $Paths) {
    try { $now = Get-InputHashes $Root $Paths } catch { return "stale: $($_.Exception.Message)" }
    foreach ($name in @($Inputs.Keys) + @($now.Keys) | Sort-Object -Unique) {
        if ($Inputs[$name] -cne $now[$name]) { return "stale: $name" }
    }
    return 'current'
}

# Inputs every guest result shares, besides its own package folder.
function Get-SharedAddonInputs {
    'Cargo.toml', 'Cargo.lock', 'sdk', 'game/runtime/addon-worker', 'game/runtime/bindings',
    'tools/addons', 'tools/windows', 'tools/workspace.ps1', 'tools/discovery.ps1', 'tools/tests/expected.psd1'
}
