#Requires -Version 7.2

function Invoke-RunRetention {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string] $DataRoot,
        [Parameter(Mandatory)][string[]] $Subjects,
        [ValidateRange(1, [int]::MaxValue)][int] $Keep = 5,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string] $CurrentRun,
        [switch] $ReportTiming
    )

    if ($ReportTiming) {
        $total = [Diagnostics.Stopwatch]::StartNew()
        $phase = [Diagnostics.Stopwatch]::new()
        [long] $inspectTicks = 0
        [long] $orderTicks = 0
        [long] $checkTicks = 0
        [long] $removeTicks = 0
        $checked = 0
    }

    $removedRuns = 0
    $removedFolders = 0
    $skipped = 0
    $claimsRemoved = 0
    $comparison = [StringComparison]::OrdinalIgnoreCase
    $runPattern = '^(?:\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}(?:_\d{2,})?|\d{4}-\d{2}-\d{2}T\d{2}-\d{2}-\d{2}\.\d{3}Z-[0-9a-f]{8})(?:-(?=[a-z0-9-]{1,40}$)[a-z0-9]+(?:-[a-z0-9]+)*)?$'

    # Inspect every ancestor, including the volume root; never resolve through links.
    function Assert-RetentionPath([string] $Path) {
        $full = [IO.Path]::GetFullPath($Path)
        $cursor = $full
        while ($cursor) {
            $item = Get-Item -LiteralPath $cursor -Force -ErrorAction Stop
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
                throw "Linked path: $cursor"
            }
            $parent = [IO.Directory]::GetParent($cursor)
            $cursor = if ($parent) { $parent.FullName } else { $null }
        }
        return (Get-Item -LiteralPath $full -Force -ErrorAction Stop)
    }

    # Enumerate explicitly rather than using recursive traversal across unknown entries.
    function Get-RetentionEntries([string] $Path, [switch] $InspectOnly) {
        $rootItem = Assert-RetentionPath $Path
        if (!$rootItem.PSIsContainer) { throw "Expected run directory: $Path" }
        $pending = [Collections.Generic.Stack[string]]::new()
        $entries = [Collections.Generic.List[object]]::new()
        $pending.Push($rootItem.FullName)
        while ($pending.Count) {
            $directory = $pending.Pop()
            foreach ($entry in Get-ChildItem -LiteralPath $directory -Force -ErrorAction Stop) {
                if (($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
                    throw "Linked entry: $($entry.FullName)"
                }
                if (!$InspectOnly) { $entries.Add($entry) }
                if ($entry.PSIsContainer) { $pending.Push($entry.FullName) }
            }
        }
        # Preflight visits every entry. Only the fresh removal pass needs a sorted list.
        if ($InspectOnly) { return }
        # Children before parents, with the run directory last.
        $entries | Sort-Object { $_.FullName.Length } -Descending
        $rootItem
    }

    function Read-RetentionReceipt([string] $Path, [string] $Subject, [string] $Run) {
        $item = Assert-RetentionPath "$Path/result.json"
        if ($item.PSIsContainer) { throw 'Receipt is a directory.' }
        $document = [Text.Json.JsonDocument]::Parse((Get-Content -LiteralPath $item.FullName -Raw -ErrorAction Stop))
        try {
            $receipt = $document.RootElement
            $finishedText = $receipt.GetProperty('finishedAt').GetString()
            $finished = [DateTimeOffset]::MinValue
            if ($receipt.GetProperty('subject').GetString() -cne $Subject -or
                $receipt.GetProperty('run').GetString() -cne $Run -or
                $receipt.GetProperty('result').GetString() -cnotin @('pass', 'listed', 'fail', 'blocked') -or
                $finishedText -cnotmatch '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,7})?(?:Z|[+-]\d{2}:\d{2})$' -or
                ![DateTimeOffset]::TryParse($finishedText, [Globalization.CultureInfo]::InvariantCulture,
                    [Globalization.DateTimeStyles]::None, [ref] $finished) -or
                $finished -gt [DateTimeOffset]::UtcNow) {
                throw 'Missing or mismatched terminal receipt.'
            }
            # Keep historical list-only receipts separate from completed product runs.
            $list = [Text.Json.JsonElement]::new()
            $isList = $receipt.TryGetProperty('listOnly', [ref] $list) -and $list.ValueKind -eq 'True'
            return [pscustomobject]@{ Finished = $finished; ListOnly = $isList }
        } finally { $document.Dispose() }
    }

    try {
        $workspace = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')).TrimEnd([char[]]'\/')
        $gitRoot = & git -C $workspace rev-parse --show-toplevel 2>$null
        if ($LASTEXITCODE -ne 0 -or !$gitRoot -or
            ![IO.Path]::GetFullPath([string]$gitRoot).TrimEnd([char[]]'\/').Equals($workspace, $comparison)) {
            throw 'Cannot verify owning Git workspace.'
        }
        $ownedData = Join-Path $workspace '.data'
        $fixturePrefix = (Join-Path $ownedData 'tmp') + [IO.Path]::DirectorySeparatorChar
        $dataPath = [IO.Path]::GetFullPath($DataRoot).TrimEnd([char[]]'\/')
        if (!$dataPath.Equals($ownedData, $comparison) -and !$dataPath.StartsWith($fixturePrefix, $comparison)) {
            throw 'DataRoot must be owning .data or a disposable fixture beneath .data/tmp/.'
        }
        if (!(Assert-RetentionPath $dataPath).PSIsContainer) { throw 'DataRoot is not a directory.' }
        # Only what the reviewed inventory names as produced today. Unknown subjects stay untouched.
        $inventory = Import-PowerShellDataFile "$PSScriptRoot/tests/expected.psd1" -ErrorAction Stop
        $allowed = @($inventory.Subjects | Where-Object State -eq 'current' | ForEach-Object Id) +
            @($inventory.Packages | Where-Object State -eq 'current' | ForEach-Object Path)

        # A name older than a day cannot be issued again, so its claim has done its work.
        $claims = Join-Path $dataPath 'tmp/run-claims'
        if (Test-Path -LiteralPath $claims) {
            if (!(Assert-RetentionPath $claims).PSIsContainer) { throw 'Invalid claim directory.' }
            $cutoff = [DateTime]::UtcNow.AddDays(-1)
            foreach ($claim in Get-ChildItem -LiteralPath $claims -File -Force -ErrorAction Stop) {
                if ($claim.Name -cnotmatch $runPattern -or $claim.LastWriteTimeUtc -ge $cutoff -or
                    ($claim.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
                [IO.File]::Delete($claim.FullName)
                $claimsRemoved++
            }
        }

        foreach ($subject in ($Subjects | Select-Object -Unique)) {
            if ($subject -cnotin $allowed) {
                Write-Warning "Retention skipped disallowed subject '$subject'."
                $skipped++
                continue
            }
            $validation = Join-Path $dataPath "validation/$subject"
            try {
                if (!(Test-Path -LiteralPath $validation -ErrorAction Stop)) { continue }
                if (!(Assert-RetentionPath $validation).PSIsContainer) { throw 'Invalid validation subject.' }
                $completed = @(
                    foreach ($entry in Get-ChildItem -LiteralPath $validation -Force -ErrorAction Stop) {
                        if ($entry.Name -cnotmatch $runPattern -or !$entry.PSIsContainer) { continue }
                        $stamp = [DateTime]::MinValue
                        $format = if ($entry.Name[10] -eq 'T') { 'yyyy-MM-ddTHH-mm-ss.fffZ' } else { 'yyyy-MM-dd_HH-mm-ss' }
                        if (![DateTime]::TryParseExact($entry.Name.Substring(0, $format.Length), $format,
                                [Globalization.CultureInfo]::InvariantCulture,
                                [Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal,
                                [ref] $stamp)) { continue }
                        try {
                            $receipt = Read-RetentionReceipt $entry.FullName $subject $entry.Name
                            [pscustomobject]@{ Run = $entry.Name; Start = $stamp; Finished = $receipt.Finished; ListOnly = $receipt.ListOnly }
                        } catch {
                            Write-Warning "Retention skipped $subject/$($entry.Name): $_"
                            $skipped++
                        }
                    }
                )
                # Each kind keeps its own newest runs, so a list never pushes out a run that tested something.
                $old = @(foreach ($isList in $false, $true) {
                        $completed | Where-Object ListOnly -eq $isList | Sort-Object Start,Finished -Descending | Select-Object -Skip $Keep
                    })
                foreach ($candidate in $old) {
                    if ($candidate.Run -ceq $CurrentRun) { continue }
                    try {
                        $paths = @()
                        foreach ($tree in 'logs', 'testing', 'validation') {
                            $path = [IO.Path]::GetFullPath((Join-Path $dataPath "$tree/$subject/$($candidate.Run)"))
                            $prefix = $dataPath + [IO.Path]::DirectorySeparatorChar
                            if (!$path.StartsWith($prefix, $comparison)) { throw 'Run escapes DataRoot.' }
                            if (Test-Path -LiteralPath $path -ErrorAction Stop) {
                                # Preflight all mirrors before removing any of this run.
                                if ($ReportTiming) { $phase.Restart() }
                                $null = Get-RetentionEntries $path -InspectOnly
                                if ($ReportTiming) { $inspectTicks += $phase.ElapsedTicks }
                                $paths += $path
                            }
                        }
                        $null = Read-RetentionReceipt (Join-Path $validation $candidate.Run) $subject $candidate.Run
                        foreach ($path in $paths) {
                            if ($ReportTiming) { $phase.Restart() }
                            $ordered = @(Get-RetentionEntries $path)
                            if ($ReportTiming) { $orderTicks += $phase.ElapsedTicks }
                            foreach ($entry in $ordered) {
                                if ($ReportTiming) { $phase.Restart() }
                                $null = Assert-RetentionPath $entry.FullName
                                if ($ReportTiming) {
                                    $checkTicks += $phase.ElapsedTicks
                                    $checked++
                                    $phase.Restart()
                                }
                                # No recursive removal: a newly appearing child causes a safe failure.
                                if ($entry.PSIsContainer) { [IO.Directory]::Delete($entry.FullName, $false) }
                                else { [IO.File]::Delete($entry.FullName) }
                                if ($ReportTiming) { $removeTicks += $phase.ElapsedTicks }
                            }
                            $ordered = $null
                            $removedFolders++
                        }
                        $removedRuns++
                    } catch {
                        Write-Warning "Retention skipped $subject/$($candidate.Run): $_"
                        $skipped++
                    }
                }
            } catch {
                Write-Warning "Retention skipped subject '$subject': $_"
                $skipped++
            }
        }
    } catch {
        Write-Warning "Retention skipped: $_"
        $skipped++
    }
    if ($ReportTiming) {
        $total.Stop()
        # Completed operations only. Setup, receipts, claims and interrupted work stay in other.
        $other = $total.ElapsedTicks - $inspectTicks - $orderTicks - $checkTicks - $removeTicks
        $ms = @($total.ElapsedTicks, $inspectTicks, $orderTicks, $checkTicks, $removeTicks, $other |
            ForEach-Object { [math]::Round($_ * 1000.0 / [Diagnostics.Stopwatch]::Frequency, 3) })
        Write-Information -InformationAction Continue -MessageData ([string]::Format(
            [Globalization.CultureInfo]::InvariantCulture,
            'Retention ms total={0} inspect={1} order={2} recheck={3} remove={4} other={5} checked={6}',
            [object[]]($ms + $checked)))
    }
    [pscustomobject]@{
        RemovedRuns = $removedRuns; RemovedFolders = $removedFolders; Skipped = $skipped; ClaimsRemoved = $claimsRemoved
    }
}
