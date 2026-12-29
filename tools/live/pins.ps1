#Requires -Version 7.2
[CmdletBinding(DefaultParameterSetName = 'Library')]
param(
    [Parameter(Mandatory, ParameterSetName = 'Snapshot')][switch] $Snapshot,
    [Parameter(Mandatory, ParameterSetName = 'Verify')][switch] $VerifySource,
    [Parameter(ParameterSetName = 'Verify')][AllowEmptyCollection()][array] $DiagnosticSourceInputs,
    [Parameter(Mandatory, ParameterSetName = 'Identity')][switch] $ProjectIdentity,
    [Parameter(Mandatory, ParameterSetName = 'Verify')]
    [Parameter(Mandatory, ParameterSetName = 'Generate')]
    [ValidatePattern('\A[0-9a-f]{40}\z')][string] $Commit,
    [Parameter(Mandatory, ParameterSetName = 'Verify')]
    [Parameter(Mandatory, ParameterSetName = 'Generate')]
    [ValidatePattern('\A[0-9A-Fa-f]{64}\z')][string] $ExpectedSourceSha256,
    [Parameter(Mandatory, ParameterSetName = 'Generate')]
    [Parameter(Mandatory, ParameterSetName = 'Identity')][string] $StageManifest,
    [Parameter(Mandatory, ParameterSetName = 'Generate')][string] $ScenarioFile,
    [Parameter(Mandatory, ParameterSetName = 'Generate')][string] $ConnectionHooks,
    [Parameter(Mandatory, ParameterSetName = 'Generate')]
    [ValidatePattern('\A[0-9A-Fa-f]{64}\z')][string] $HookSha256,
    [Parameter(Mandatory, ParameterSetName = 'Generate')]
    [Parameter(ParameterSetName = 'Identity')]
    [ValidatePattern('\A[0-9A-Fa-f]{64}\z')][string] $ProtocolSha256,
    [Parameter(ParameterSetName = 'Generate')]
    [Parameter(ParameterSetName = 'Identity')][string] $TrialMode,
    [Parameter(ParameterSetName = 'Generate')]
    [ValidatePattern('\A[0-9A-Fa-f]{64}\z')][string] $TrialProfileSha256,
    [Parameter(ParameterSetName = 'Identity')]
    [ValidatePattern('\A[0-9A-Fa-f]{64}\z')][string] $TrialMismatchSha256,
    [Parameter(ParameterSetName = 'Generate')][string] $TrialMismatchRelease,
    [Parameter(ParameterSetName = 'Generate')]
    [ValidatePattern('\A[0-9A-Fa-f]{64}\z')][string] $TrialMismatchReleaseSha256
)

function Invoke-LivePinGit([string] $Root, [string[]] $Arguments) {
    # Preserve NUL-separated paths exactly without interpreting Git's quoting.
    $start = [Diagnostics.ProcessStartInfo]::new('git')
    $start.WorkingDirectory = $Root
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = [Text.UTF8Encoding]::new($false, $true)
    $start.ArgumentList.Add('--no-optional-locks')
    foreach ($argument in $Arguments) { $start.ArgumentList.Add($argument) }
    $process = [Diagnostics.Process]::Start($start)
    try {
        $stderr = $process.StandardError.ReadToEndAsync()
        $stdout = $process.StandardOutput.ReadToEnd()
        $process.WaitForExit()
        if ($process.ExitCode -ne 0) { throw "Git source observation failed: $($stderr.Result.Trim())" }
        $stdout
    } finally {
        $process.Dispose()
    }
}

function Get-LivePinFile([string] $Path) {
    $entry = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if ($entry.PSIsContainer -or ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected an ordinary file: $Path"
    }
    $stream = [IO.File]::Open($entry.FullName, 'Open', 'Read', 'Read')
    try {
        [ordered]@{
            Length = $stream.Length
            Sha256 = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream))
        }
    } finally {
        $stream.Dispose()
    }
}

function Get-LiveLaneLimitPins([string] $LiveRoot) {
    $paths = [ordered]@{
        LaneLimitPlannerSha256 = Join-Path $LiveRoot 'scenarios/lane-limit.ps1'
        LaneLimitAdapterSha256 = Join-Path $LiveRoot 'session/lane-limit.ps1'
    }
    $plannerPresent = Test-Path -LiteralPath $paths.LaneLimitPlannerSha256
    $adapterPresent = Test-Path -LiteralPath $paths.LaneLimitAdapterSha256
    if ($plannerPresent -ne $adapterPresent) {
        throw 'LaneLimit pin generation requires both tools/live/scenarios/lane-limit.ps1 and tools/live/session/lane-limit.ps1.'
    }

    $hashes = [ordered]@{}
    if ($plannerPresent) {
        foreach ($name in $paths.Keys) {
            $file = Get-LivePinFile $paths[$name]
            if ($file.Length -le 0) { throw "A LaneLimit input is empty: $($paths[$name])" }
            $hashes.Add($name, $file.Sha256)
        }
    }
    $hashes
}

function Get-LivePinSourceRows([string] $Root, [string] $Status) {
    if (!$Status) { return }
    if (!$Status.EndsWith([char]0)) { throw 'Incomplete NUL-delimited Git status.' }
    $paths = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    foreach ($entry in $Status.TrimEnd([char]0).Split([char]0)) {
        if ($entry -cnotmatch '\A(?<state>..)[ ](?<path>[^\r\n]+)\z') { throw 'Malformed Git status entry.' }
        $state = $Matches.state
        $path = $Matches.path
        if ($state -cnotmatch '\A(?:\?\?|[AM ][AM ])\z' -or $state -ceq '  ' -or
            $path -match '\\|:|(?:^|/)\.{1,2}(?:/|$)|//|^/|/$') {
            throw "Missing, conflicted or unsupported product input: $state $path"
        }
        $paths.Add($path, $state)
    }
    $sorted = [string[]] @($paths.Keys)
    [Array]::Sort($sorted, [StringComparer]::Ordinal)
    foreach ($path in $sorted) {
        $file = Get-LivePinFile (Join-Path $Root $path)
        [ordered]@{ Path = $path; Status = $paths[$path]; Length = $file.Length; Sha256 = $file.Sha256 }
    }
}

function Get-LivePinSource([string] $Root) {
    $revision = (Invoke-LivePinGit $Root @('rev-parse', 'HEAD')).Trim()
    if ($revision -cnotmatch '\A[0-9a-f]{40}\z') { throw 'Expected a full source revision.' }
    $branch = (Invoke-LivePinGit $Root @('branch', '--show-current')).Trim()
    $top = (Invoke-LivePinGit $Root @('rev-parse', '--show-toplevel')).Trim()
    if ($branch -cne 'main' -or [IO.Path]::GetFullPath($top) -ne $Root) {
        throw 'Live pins require the primary main checkout.'
    }

    # HEAD identifies unchanged tracked source. Product inputs changed on
    # disk or in the index are separately named and hashed.
    $scope = @(
        '.cargo', 'Cargo.toml', 'Cargo.lock', 'xmake.lua', 'game', 'engine',
        'editor', 'assets', 'addons', 'experiences', 'sdk', 'tools'
    )
    $arguments = @('status', '--porcelain=v1', '-z', '--untracked-files=all', '--no-renames', '--') + $scope
    $status = Invoke-LivePinGit $Root $arguments
    $rows = @(Get-LivePinSourceRows $Root $status)
    if ((Invoke-LivePinGit $Root $arguments) -cne $status -or
        (Invoke-LivePinGit $Root @('rev-parse', 'HEAD')).Trim() -cne $revision) {
        throw 'Source changed while collecting product inputs.'
    }
    $canonical = [ordered]@{ Commit = $revision; SourceInputs = $rows } | ConvertTo-Json -Compress -Depth 5
    [ordered]@{
        Commit = $revision
        SourceSha256 = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($canonical)))
        SourceInputs = $rows
    }
}

function ConvertTo-LiveDiagnosticSourceIndex([array] $Inventory) {
    if ($Inventory.Count -gt 4096) { return $null }
    $index = [Collections.Generic.Dictionary[string, object]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($row in $Inventory) {
        if ($row -isnot [Collections.IDictionary] -or
            $row.Path -isnot [string] -or $row.Path.Length -gt 512 -or
            $row.Path -cnotmatch '\A[\x20-\x7e]+\z' -or $row.Path -match '[\\:<>|"*?]' -or
            $row.Sha256 -isnot [string] -or $row.Sha256 -notmatch '\A[0-9a-f]{64}\z' -or
            ($row.Length -isnot [int] -and $row.Length -isnot [long]) -or $row.Length -lt 0 -or
            $row.Status -isnot [string] -or $row.Status -cnotmatch '\A(?:\?\?|[AM ][AM ])\z' -or
            $row.Status -ceq '  ') { return $null }

        foreach ($segment in $row.Path.Split('/')) {
            if (!$segment -or $segment.StartsWith(' ') -or $segment -match '[. ]\z' -or
                $segment -match '\A(?:\.git|CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])(?:\.|\z)') { return $null }
        }
        if (!$index.TryAdd($row.Path, $row)) { return $null }
    }
    ,$index
}

function Compare-LiveDiagnosticSourceInventory {
    [CmdletBinding()]
    param(
        [AllowNull()][AllowEmptyCollection()][array] $Before,
        [AllowNull()][AllowEmptyCollection()][array] $After,
        [ValidateRange(1,128)][int] $Limit = 64
    )

    if ($null -eq $Before -or $null -eq $After) {
        return [pscustomobject]@{ Status = 'unavailable'; Changes = @() }
    }
    $previous = ConvertTo-LiveDiagnosticSourceIndex $Before
    $current = ConvertTo-LiveDiagnosticSourceIndex $After
    if ($null -eq $previous -or $null -eq $current) {
        return [pscustomobject]@{ Status = 'invalid'; Changes = @() }
    }

    $paths = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $paths.UnionWith($current.Keys)
    $paths.UnionWith($previous.Keys)
    $ordered = [string[]] @($paths)
    [Array]::Sort($ordered, [StringComparer]::Ordinal)
    $changes = [Collections.Generic.List[object]]::new()
    $status = 'ok'
    foreach ($path in $ordered) {
        $old = $previous[$path]
        $new = $current[$path]
        $class = if ($null -eq $old) { 'added' }
        elseif ($null -eq $new) { 'removed' }
        elseif ($old.Path -cne $new.Path -or $old.Sha256 -ne $new.Sha256 -or
                $old.Length -ne $new.Length -or $old.Status -cne $new.Status) { 'changed' }
        else { continue }
        if ($changes.Count -eq $Limit) {
            $status = 'truncated'
            break
        }
        $changes.Add([pscustomobject]@{ Path = $path; Change = $class })
    }
    [pscustomobject]@{ Status = $status; Changes = $changes.ToArray() }
}

function Get-LiveSourceMismatchHint($Observed, [string] $Revision, [string] $Digest, [array] $ReviewedRows) {
    if ($Observed.Commit -cne $Revision -or $Observed.SourceSha256 -eq $Digest -or
        $null -eq $ReviewedRows -or $ReviewedRows.Count -gt 4096) { return }

    $delta = Compare-LiveDiagnosticSourceInventory -Before $ReviewedRows -After $Observed.SourceInputs
    if ($delta.Status -cne 'ok' -or !$delta.Changes.Count) { return }
    # Disclose only reviewed ordinary docs. Any other changed path keeps the generic failure.
    $ordinaryPaths = @('editor/README.md', 'experiences/movement/README.md')
    foreach ($change in $delta.Changes) {
        if ($change.Path -cnotin $ordinaryPaths) { return }
    }

    $canonicalRows = @(foreach ($row in $ReviewedRows) {
        [ordered]@{ Path = $row.Path; Status = $row.Status; Length = $row.Length; Sha256 = $row.Sha256 }
    })
    $canonical = [ordered]@{ Commit = $Revision; SourceInputs = $canonicalRows } | ConvertTo-Json -Compress -Depth 5
    $reviewedDigest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($canonical)))
    if ($reviewedDigest -ne $Digest) { return }

    foreach ($change in $delta.Changes) { "$($change.Change) $($change.Path)" }
}

function Assert-LivePinSource($Observed, [string] $Revision, [string] $Digest) {
    if ($Observed.Commit -cne $Revision -or $Observed.SourceSha256 -cne $Digest.ToUpperInvariant()) {
        throw 'The current revision or product inputs differ from the reviewed source capture.'
    }
}

function Assert-LivePinStageLayout([string] $Stage, [string[]] $Files) {
    $directories = @{ '' = @{} }
    foreach ($path in $Files) {
        $parent = ''
        $parts = $path.Split('/')
        for ($i = 0; $i -lt ($parts.Count - 1); $i++) {
            $name = $parts[$i]
            $directories[$parent][$name] = $true
            $parent = if ($parent) { "$parent/$name" } else { $name }
            if (!$directories.ContainsKey($parent)) { $directories[$parent] = @{} }
        }
        $directories[$parent][$parts[-1]] = $false
    }
    foreach ($relative in @($directories.Keys | Sort-Object Length)) {
        $path = if ($relative) { Join-Path $Stage $relative } else { $Stage }
        $folder = Get-Item -LiteralPath $path -Force -ErrorAction Stop
        if (!$folder.PSIsContainer -or ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Expected an ordinary staged directory: $relative"
        }
        $children = @(Get-ChildItem -LiteralPath $path -Force -ErrorAction Stop)
        $expected = $directories[$relative]
        if ($children.Count -ne $expected.Count) { throw "Unexpected staged contents: $relative" }
        foreach ($child in $children) {
            if ($child.Name -cnotin $expected.Keys -or $child.PSIsContainer -ne $expected[$child.Name] -or
                ($child.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw "Unexpected staged entry: $relative/$($child.Name)"
            }
        }
    }
}
function Get-LiveMovementDefinitions {
    'experiences/movement/experience.toml'
    'experiences/movement/shared/profile.toml'
    'experiences/movement/client/profile.toml'
    'experiences/movement/server/profile.toml'
    'addons/rust/movement/addon.toml'
    'addons/rust/movement/client/profile.toml'
    'addons/rust/movement/server/profile.toml'
}

function Get-LiveProjectIdentity {
    [CmdletBinding(PositionalBinding = $false)]
    param(
        [Parameter(Mandatory, Position = 0)][string] $MovementRoot,
        [Parameter(Position = 1)] $VerifiedFiles,
        [ValidateSet('1', '2', '3', '4')][uint32] $Schema = 1,
        [switch] $Trial
    )

    # Non-default schemas use the same verified source bytes with an explicit schema selector.
    if ($Schema -eq 2 -and !$VerifiedFiles) {
        throw 'Diagnostic schema 2 requires verified stage files.'
    }
    if (($Schema -ge 3) -ne $Trial.IsPresent -or ($Trial -and !$VerifiedFiles)) {
        throw 'Trial schemas require explicit trial routing and verified stage files.'
    }

    # BinaryWriter writes integer fields in little-endian order.
    $tickHz = 60
    $module = '.data/exports/addons/rust/movement/addon.wasm'
    $parts = [Collections.Generic.List[byte[]]]::new()
    $parts.Add([Text.Encoding]::UTF8.GetBytes('movement'))
    foreach ($relative in Get-LiveMovementDefinitions) {
        $bytes = [IO.File]::ReadAllBytes((Join-Path $MovementRoot $relative))
        if (!$bytes.Length) { throw "Empty staged project definition: $relative" }
        if ($VerifiedFiles) {
            $verified = @($VerifiedFiles | Where-Object Path -CEQ "movement/$relative")
            $digest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
            if ($verified.Count -ne 1 -or $verified[0].Length -ne $bytes.Length -or $verified[0].Sha256 -cne $digest) {
                throw "Staged project definition changed after verification: $relative"
            }
        }
        $parts.Add($bytes)
    }
    $parts.Add([Text.Encoding]::UTF8.GetBytes('movement-rust'))
    $parts.Add([Text.Encoding]::UTF8.GetBytes('0.1.0'))

    $moduleFile = Get-LivePinFile (Join-Path $MovementRoot $module)
    if (!$moduleFile.Length) { throw 'Empty staged Rust movement module.' }
    if ($VerifiedFiles) {
        $verified = @($VerifiedFiles | Where-Object Path -CEQ "movement/$module")
        if ($verified.Count -ne 1 -or $verified[0].Length -ne $moduleFile.Length -or
            $verified[0].Sha256 -cne $moduleFile.Sha256) {
            throw 'Staged Rust movement module changed after verification.'
        }
    }

    $stream = [IO.MemoryStream]::new()
    $writer = [IO.BinaryWriter]::new($stream)
    try {
        $writer.Write([Text.Encoding]::ASCII.GetBytes('wreckshop.movement'))
        $writer.Write([byte]0)
        $writer.Write($Schema)
        $writer.Write([uint32]$tickHz)
        foreach ($part in $parts) {
            $writer.Write([uint64]$part.Length)
            $writer.Write($part)
        }
        $writer.Write([Convert]::FromHexString($moduleFile.Sha256))
        $writer.Flush()
        $stream.Position = 0
        [ordered]@{
            Schema = $Schema
            TickHz = $tickHz
            ProtocolSha256 = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream))
        }
    } finally {
        $writer.Dispose()
    }
}

function Assert-LiveProjectIdentity($Identity, [string] $ExpectedSha256) {
    if ($Identity.ProtocolSha256 -cne $ExpectedSha256.ToUpperInvariant()) {
        throw 'Staged movement project identity differs from the reviewed protocol SHA-256.'
    }
}

function Get-LivePinStage([string] $Root, [string] $ManifestPath, $Roles, $TrialRoute) {
    $stage = Split-Path -Parent $ManifestPath
    $run = Split-Path -Parent $stage
    $subject = Join-Path $Root '.data/testing/experiences/movement/multiplayer'
    if ((Split-Path -Parent $run) -ne $subject -or (Split-Path -Leaf $stage) -cne 'stage' -or
        (Split-Path -Leaf $ManifestPath) -cne 'stage.json') {
        throw 'Use the existing stage.json of an owned primary multiplayer run.'
    }
    $manifestFile = Get-LivePinFile $ManifestPath
    $manifest = Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json -AsHashtable
    if ($manifest.schema -ne 1 -or $manifest.subject -cne 'experiences/movement/multiplayer' -or
        $manifest.run -cne (Split-Path -Leaf $run) -or $manifest.roleTarget -cne 'windows-x64' -or
        $manifest.projectRoots.blank -cne 'blank' -or $manifest.projectRoots.movement -cne 'movement') {
        throw 'Unexpected live stage identity.'
    }

    if ($TrialRoute) {
        Assert-LiveTrialStageFields $Root $manifest $TrialRoute
    } elseif ($manifest.Contains('trial')) {
        throw 'A gameplay trial stage requires explicit trial mode.'
    }

    $artifactPins = [ordered]@{}
    $programs = foreach ($role in $Roles.Keys) {
        $record = @($manifest.programs | Where-Object role -CEQ $role)
        $relative = [IO.Path]::GetRelativePath($Root, $Roles[$role]).Replace('\', '/')
        $observed = Get-LivePinFile $Roles[$role]
        if ($record.Count -ne 1 -or $record[0].workspacePath -cne $relative -or
            $observed.Length -le 0 -or $record[0].length -ne $observed.Length -or
            $record[0].sha256 -cne $observed.Sha256) {
            throw "Built $role artifact differs from the staged identity."
        }
        $artifactPins[$role] = $observed.Sha256
        [ordered]@{ Role = $role; Path = $relative; Length = $observed.Length; Sha256 = $observed.Sha256 }
    }
    if ($manifest.programs.Count -ne $Roles.Count) { throw 'Unexpected stage role entries.' }

    $profileFiles = @('experience.toml', 'shared/profile.toml', 'client/profile.toml', 'server/profile.toml')
    $blank = @($profileFiles | ForEach-Object { "experiences/blank/$_" })
    $module = '.data/exports/addons/rust/movement/addon.wasm'
    $movement = @(Get-LiveMovementDefinitions) + $module
    $projects = [ordered]@{ blank = $blank; movement = $blank + $movement }
    $layout = @('stage.json') + @(foreach ($project in $projects.Keys) {
        foreach ($relative in $projects[$project]) { "$project/$relative" }
    })
    Assert-LivePinStageLayout $stage $layout
    $files = foreach ($project in $projects.Keys) {
        foreach ($relative in $projects[$project]) {
            $path = "$project/$relative"
            $record = @($manifest.files | Where-Object path -CEQ $path)
            $current = Get-LivePinFile (Join-Path $stage $path)
            $original = Get-LivePinFile (Join-Path $Root $relative)
            if ($record.Count -ne 1 -or $record[0].workspacePath -cne $relative -or
                $current.Length -le 0 -or $record[0].length -ne $current.Length -or
                $record[0].sha256 -cne $current.Sha256 -or $original.Sha256 -cne $current.Sha256) {
                throw "Staged input differs from its recorded or current source: $path"
            }
            if ($relative -ceq $module) { $artifactPins.module = $current.Sha256 }
            [ordered]@{ Path = $path; Length = $current.Length; Sha256 = $current.Sha256 }
        }
    }
    if ($manifest.files.Count -ne $files.Count -or
        (Get-LivePinFile $ManifestPath).Sha256 -cne $manifestFile.Sha256) {
        throw 'Unexpected or changed stage manifest.'
    }
    [ordered]@{
        RunPath = $run
        ManifestSha256 = $manifestFile.Sha256
        ArtifactSha256 = $artifactPins
        Programs = @($programs)
        Files = @($files)
        ProjectIdentity = if ($TrialRoute) {
            Get-LiveProjectIdentity (Join-Path $stage 'movement') $files -Schema $TrialRoute.ProjectSchema -Trial
        } else {
            Get-LiveProjectIdentity (Join-Path $stage 'movement') $files
        }
    }
}

function Format-LivePinData($Value, [int] $Depth = 0) {
    $indent = '    ' * $Depth
    $child = "$indent    "
    if ($Value -is [Collections.IDictionary]) {
        $entries = foreach ($key in $Value.Keys) {
            if ($key -cnotmatch '\A[A-Za-z][A-Za-z0-9]*\z') { throw 'Invalid pin field name.' }
            "$child$key = $(Format-LivePinData $Value[$key] ($Depth + 1))"
        }
        "@{`n$($entries -join [char]10)`n$indent}"
    } elseif ($Value -is [array]) {
        if (!$Value.Count) { return '@()' }
        $entries = foreach ($entry in $Value) { "$child$(Format-LivePinData $entry ($Depth + 1))" }
        "@(`n$($entries -join [char]10)`n$indent)"
    } elseif ($Value -is [string]) {
        "'" + $Value.Replace("'", "''") + "'"
    } elseif ($Value -is [int] -or $Value -is [long]) {
        $Value.ToString([Globalization.CultureInfo]::InvariantCulture)
    } else {
        throw 'Unsupported pin field value.'
    }
}

if ($MyInvocation.InvocationName -eq '.') { return }
$ErrorActionPreference = 'Stop'
if ($PSCmdlet.ParameterSetName -eq 'Library') { throw 'Choose snapshot, source verification, project identity, or pin generation.' }
$root = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '../..')).FullName
if (!$ProjectIdentity) {
    $source = Get-LivePinSource $root
    if ($Snapshot) { $source; return }
    try {
        Assert-LivePinSource $source $Commit $ExpectedSourceSha256
    } catch {
        if ($VerifySource -and $null -ne $DiagnosticSourceInputs) {
            try {
                foreach ($hint in Get-LiveSourceMismatchHint $source $Commit $ExpectedSourceSha256 $DiagnosticSourceInputs) {
                    Write-Warning "Source input $hint" -WarningAction Continue
                }
            } catch {
                # The original verification error remains authoritative.
            }
        }
        throw
    }
    if ($VerifySource) { return }
}

$data = Join-Path $root '.data'
$manifestPath = [IO.Path]::GetFullPath($StageManifest, $root)
$trialRoute = $null
$trialProfile = $null
if ($PSBoundParameters.ContainsKey('TrialMode')) {
    if (Test-Path Env:WRECKSHOP_VALIDATION_SLOT) { throw 'Gameplay trial uses primary staged roles.' }
    . (Join-Path $PSScriptRoot 'trial-stage.ps1')
    $runName = Split-Path -Leaf (Split-Path -Parent (Split-Path -Parent $manifestPath))
    $trialRoute = Get-LiveTrialRoute (Join-Path $data 'build') $TrialMode $runName
    $roles = $trialRoute.Programs
    if (!$ProjectIdentity -and (!$TrialProfileSha256 -or !$TrialMismatchRelease -or !$TrialMismatchReleaseSha256)) {
        throw 'Gameplay trial pin capture requires the reviewed profile and mismatch role release.'
    }
} elseif ($TrialProfileSha256 -or $TrialMismatchSha256 -or $TrialMismatchRelease -or $TrialMismatchReleaseSha256) {
    throw 'Gameplay trial pins require an explicit trial mode.'
} else {
    . (Join-Path $PSScriptRoot 'roles.ps1')
    $rolePaths = Get-LiveRolePaths
    $roles = [ordered]@{ client = $rolePaths.Client; server = $rolePaths.Server; worker = $rolePaths.ServerWorker }
}
$stage = Get-LivePinStage $root $manifestPath $roles $trialRoute
$identity = $stage.ProjectIdentity
if ($trialRoute) {
    $trialProfile = Get-LiveTrialProfile $trialRoute $root
    if ($TrialMismatchSha256) {
        $image = Get-LivePinFile $trialRoute.MismatchClient
        if (!$image.Length -or $image.Sha256 -cne $TrialMismatchSha256.ToUpperInvariant() -or
            $image.Sha256 -ceq $stage.ArtifactSha256.client) {
            throw 'The distinct gameplay trial mismatch image differs from its reviewed pin.'
        }
        $identity = Get-LiveProjectIdentity (Join-Path (Split-Path -Parent $manifestPath) 'movement') $stage.Files -Schema $trialRoute.MismatchSchema -Trial
        $identity.Add('TrialMismatchSha256', $image.Sha256)
    }
    $identity.Add('TrialProfile', $trialProfile)
    if ($TrialProfileSha256 -and $trialProfile.SupplementalGameplayProfileSha256 -cne $TrialProfileSha256.ToUpperInvariant()) {
        throw 'Gameplay trial profile differs from its reviewed pin.'
    }
}
if ($ProtocolSha256) { Assert-LiveProjectIdentity $identity $ProtocolSha256 }
if ($ProjectIdentity) { $identity; return }
$scenarioPath = [IO.Path]::GetFullPath($ScenarioFile, $root)
if ($trialRoute -and $scenarioPath -ine (Join-Path $PSScriptRoot 'scenarios/first-playable.psd1')) {
    throw 'Gameplay trial pin capture requires the reviewed first-playable scenario.'
}
$plannerPath = Join-Path $PSScriptRoot 'scenarios/plan.ps1'
$hookPath = [IO.Path]::GetFullPath($ConnectionHooks, $root)
$scenario = Get-LivePinFile $scenarioPath
$planner = Get-LivePinFile $plannerPath
$hook = Get-LivePinFile $hookPath
if ($hook.Length -le 0 -or $hook.Sha256 -cne $HookSha256.ToUpperInvariant() -or
    $scenario.Length -le 0 -or $planner.Length -le 0) {
    throw 'The reviewed hook differs or a scenario input is empty.'
}

$laneLimitPins = Get-LiveLaneLimitPins $PSScriptRoot
$pins = [ordered]@{
    Commit = $source.Commit
    SourceSha256 = $source.SourceSha256
    SourceInputs = $source.SourceInputs
    ScenarioSha256 = $scenario.Sha256
    PlannerSha256 = $planner.Sha256
    HookSha256 = $hook.Sha256
    ProtocolSha256 = $stage.ProjectIdentity.ProtocolSha256
    ArtifactSha256 = $stage.ArtifactSha256
    RoleArtifacts = $stage.Programs
    StageManifestSha256 = $stage.ManifestSha256
    StageFiles = $stage.Files
}
foreach ($name in $laneLimitPins.Keys) { $pins.Add($name, $laneLimitPins[$name]) }
if ($trialRoute) {
    . (Join-Path $PSScriptRoot 'trial-mismatch-release.ps1')
    $releasePath = [IO.Path]::GetFullPath($TrialMismatchRelease, $root)
    $releaseBytes = [IO.File]::ReadAllBytes($releasePath)
    $releaseDigest = $TrialMismatchReleaseSha256.ToUpperInvariant()
    $release = ConvertFrom-LiveReviewedTrialMismatchRelease $releaseBytes $releaseDigest
    $mismatchPin = Get-LiveReviewedTrialMismatchPin $release $trialRoute $stage $source $root
    Assert-LiveReviewedTrialMismatchImage (Get-LivePinFile $trialRoute.MismatchClient) $release $mismatchPin
    $pins.Add('TrialProfile', $trialProfile)
    $pins.Add('TrialMismatchSha256', $mismatchPin)
    $pins.Add('TrialMismatchReleaseSha256', $releaseDigest)
}
Assert-LivePinSource (Get-LivePinSource $root) $Commit $ExpectedSourceSha256
foreach ($inputPin in @(@($scenarioPath, $scenario.Sha256), @($plannerPath, $planner.Sha256), @($hookPath, $hook.Sha256))) {
    if ((Get-LivePinFile $inputPin[0]).Sha256 -cne $inputPin[1]) { throw 'A session input changed during pin generation.' }
}
$currentStage = Get-LivePinStage $root $manifestPath $roles $trialRoute
if ($trialRoute -and (Get-LiveTrialProfile $trialRoute $root).SupplementalGameplayProfileSha256 -cne $trialProfile.SupplementalGameplayProfileSha256) {
    throw 'Gameplay trial profile changed during pin generation.'
}
if ($currentStage.ManifestSha256 -cne $stage.ManifestSha256) { throw 'The stage changed during pin generation.' }
Assert-LiveProjectIdentity $currentStage.ProjectIdentity $ProtocolSha256
if ($trialRoute) {
    Assert-LiveReviewedTrialMismatchImage (Get-LivePinFile $trialRoute.MismatchClient) $release $mismatchPin
    if ((Get-LivePinFile $releasePath).Sha256 -cne $releaseDigest) { throw 'Reviewed mismatch role release changed during pin generation.' }
}
$currentLaneLimitPins = Get-LiveLaneLimitPins $PSScriptRoot
if ($currentLaneLimitPins.Count -ne $laneLimitPins.Count) { throw 'LaneLimit inputs changed during pin generation.' }
foreach ($name in $laneLimitPins.Keys) {
    if ($currentLaneLimitPins[$name] -cne $laneLimitPins[$name]) { throw 'LaneLimit inputs changed during pin generation.' }
}
$destination = Join-Path $stage.RunPath 'live.pins.psd1'
$pinText = (Format-LivePinData $pins) + [char]10
$file = [IO.File]::Open($destination, 'CreateNew', 'Write', 'None')
try {
    $bytes = [Text.Encoding]::UTF8.GetBytes($pinText)
    $file.Write($bytes, 0, $bytes.Length)
} finally {
    $file.Dispose()
}
[pscustomobject]@{ PinsFile = $destination; Sha256 = (Get-LivePinFile $destination).Sha256 }

