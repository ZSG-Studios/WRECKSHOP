#Requires -Version 7.2
$ErrorActionPreference = 'Stop'

$tools = Split-Path -Parent $PSScriptRoot
$workspace = Split-Path -Parent $tools
$dataDirectory = Join-Path $workspace '.data'
$fixtureParent = Join-Path $dataDirectory 'tmp'
foreach ($directory in $dataDirectory, $fixtureParent) {
    $item = [IO.Directory]::CreateDirectory($directory)
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Refusing a linked fixture parent: $directory"
    }
}
$data = Join-Path $fixtureParent "run-history-$([guid]::NewGuid().ToString('N'))"
if (Test-Path -LiteralPath $data) { throw "Fixture already exists: $data" }
[void][IO.Directory]::CreateDirectory($data)

. "$tools/runs.ps1"
. "$tools/retention.ps1"

$trees = 'logs', 'testing', 'validation'

function New-HistoryFixture([string] $Subject, [string] $Run, [string] $Result, [string] $FinishedAt, [switch] $ListOnly) {
    foreach ($tree in $trees) {
        $directory = Join-Path $data "$tree/$Subject/$Run"
        [void][IO.Directory]::CreateDirectory($directory)
        switch ($tree) {
            'logs' { Set-Content -LiteralPath "$directory/test.log" -Value 'fixture log' }
            'testing' { Set-Content -LiteralPath "$directory/input.txt" -Value 'fixture input' }
            'validation' {
                if ($Result -eq 'malformed') {
                    Set-Content -LiteralPath "$directory/result.json" -Value '{'
                } else {
                    $receipt = @{ subject = $Subject; run = $Run; result = $Result }
                    if ($FinishedAt) { $receipt.finishedAt = $FinishedAt }
                    if ($ListOnly) { $receipt.listOnly = $true }
                    $receipt | ConvertTo-Json | Set-Content -LiteralPath "$directory/result.json"
                }
            }
        }
    }
}

function Assert-HistoryMirrors([string] $Subject, [string[]] $Runs, [bool] $Present) {
    foreach ($tree in $trees) {
        foreach ($run in $Runs) {
            $path = "$data/$tree/$Subject/$run"
            if ((Test-Path -LiteralPath $path -PathType Container) -ne $Present) {
                throw "Unexpected fixture directory state (expected present: $Present): $path"
            }
        }
    }
}

try {
    $testSubject = 'workspace/test'
    $defaultSubject = 'addons/rust/movement'
    $unrelatedSubject = 'workspace/build'
    $baseTime = [DateTime]::new(2025, 12, 27, 12, 0, 0, [DateTimeKind]::Utc)
    $fixtureRuns = @(
        for ($index = 0; $index -lt 8; $index++) {
            $started = $baseTime.AddMinutes($index)
            $label = if ($index % 2) { 'history-check' } else { '' }
            $run = New-RunId $started @($testSubject, $defaultSubject, $unrelatedSubject) $label
            $suffix = if ($label) { '-history-check' } else { '' }
            $timestamp = $started.ToString('yyyy-MM-dd_HH-mm-ss', [Globalization.CultureInfo]::InvariantCulture)
            if ($run -cne "$timestamp$suffix") {
                throw "Unexpected run ID: $run"
            }
            $run
        }
    )

    # Mix a legacy run into the new names to check chronological retention.
    $fixtureRuns[5] = '2025-12-27T12-05-00.000Z-1234abcd-history-check'
    # Create receipts out of order so pruning has to use the run timestamp.
    foreach ($index in 6, 0, 5, 1, 4, 2, 3) {
        $finished = $baseTime.AddMinutes($index).AddSeconds(15).ToString('o')
        $result = @('pass', 'fail', 'blocked', 'listed')[$index % 4]
        New-HistoryFixture $testSubject $fixtureRuns[$index] $result $finished
        New-HistoryFixture $defaultSubject $fixtureRuns[$index] $result $finished
        New-HistoryFixture $unrelatedSubject $fixtureRuns[$index] $result $finished
    }
    New-HistoryFixture $testSubject $fixtureRuns[7] 'interrupted'
    $repeat = New-RunId ($baseTime.AddMinutes(7)) @($testSubject) 'history-check'
    if ($repeat -cne '2025-12-27_12-07-00_02-history-check') { throw "Unexpected collision name: $repeat" }
    $malformedRun = New-RunId ($baseTime.AddMinutes(-1)) @($testSubject) 'broken-receipt'
    New-HistoryFixture $testSubject $malformedRun 'malformed'

    $pruned = Invoke-RunRetention -DataRoot $data -Subjects $testSubject -Keep 2 -CurrentRun $fixtureRuns[7] -WarningAction SilentlyContinue
    if ($pruned.RemovedRuns -ne 5 -or $pruned.RemovedFolders -ne 15 -or $pruned.Skipped -ne 2) {
        throw "Unexpected Keep 2 totals: $($pruned | ConvertTo-Json -Compress)"
    }
    Assert-HistoryMirrors $testSubject $fixtureRuns[0..4] $false
    Assert-HistoryMirrors $testSubject ($fixtureRuns[5..7] + $malformedRun) $true
    Assert-HistoryMirrors $defaultSubject $fixtureRuns[0..6] $true
    Assert-HistoryMirrors $unrelatedSubject $fixtureRuns[0..6] $true

    $default = Invoke-RunRetention -DataRoot $data -Subjects $defaultSubject -CurrentRun $fixtureRuns[6]
    if ($default.RemovedRuns -ne 2 -or $default.RemovedFolders -ne 6 -or $default.Skipped -ne 0) {
        throw "Unexpected default retention totals: $($default | ConvertTo-Json -Compress)"
    }
    Assert-HistoryMirrors $defaultSubject $fixtureRuns[0..1] $false
    Assert-HistoryMirrors $defaultSubject $fixtureRuns[2..6] $true
    Assert-HistoryMirrors $unrelatedSubject $fixtureRuns[0..6] $true

    # A subject added by the inventory is trimmed; one it does not name is left alone.
    $newSubject = 'workspace/discovery'
    $unlistedSubject = 'addons/rust/probe'
    foreach ($index in 0..6) {
        $finished = $baseTime.AddMinutes($index).AddSeconds(15).ToString('o')
        New-HistoryFixture $newSubject $fixtureRuns[$index] 'pass' $finished
        New-HistoryFixture $unlistedSubject $fixtureRuns[$index] 'pass' $finished
    }
    $added = Invoke-RunRetention -DataRoot $data -Subjects $newSubject, $unlistedSubject -CurrentRun $fixtureRuns[6] -WarningAction SilentlyContinue
    if ($added.RemovedRuns -ne 2 -or $added.RemovedFolders -ne 6 -or $added.Skipped -ne 1) {
        throw "Unexpected new-subject totals: $($added | ConvertTo-Json -Compress)"
    }
    Assert-HistoryMirrors $newSubject $fixtureRuns[0..1] $false
    Assert-HistoryMirrors $newSubject $fixtureRuns[2..6] $true
    Assert-HistoryMirrors $unlistedSubject $fixtureRuns[0..6] $true

    # Six newer lists, good and failed, do not push out one real run. Six newer runs do not push out one list.
    foreach ($oldIsList in $false, $true) {
        $suiteSubject = if ($oldIsList) { 'workspace/target' } else { 'workspace/consumers' }
        foreach ($index in 0..6) {
            $isList = ($index -gt 0) -ne $oldIsList
            $result = if ($index % 2) { 'fail' } elseif ($isList) { 'listed' } else { 'pass' }
            New-HistoryFixture $suiteSubject $fixtureRuns[$index] $result $baseTime.AddMinutes($index).AddSeconds(15).ToString('o') -ListOnly:$isList
        }
        $apart = Invoke-RunRetention -DataRoot $data -Subjects $suiteSubject -CurrentRun $fixtureRuns[6]
        if ($apart.RemovedRuns -ne 1 -or $apart.Skipped -ne 0) { throw "Unexpected list totals: $($apart | ConvertTo-Json -Compress)" }
        Assert-HistoryMirrors $suiteSubject $fixtureRuns[1] $false
        Assert-HistoryMirrors $suiteSubject ($fixtureRuns[0], $fixtureRuns[2..6] | ForEach-Object { $_ }) $true
    }

    # A claim left behind by a dead launch moves the next one on without an error.
    $staleTime = $baseTime.AddHours(1)
    if (!(Request-RunName '2025-12-27_13-00-00')) { throw 'Could not place the stale claim.' }
    $afterStale = New-RunId $staleTime @($testSubject)
    if ($afterStale -cne '2025-12-27_13-00-00_02') { throw "Stale claim was reused: $afterStale" }

    # Retention drops day-old claims and keeps fresh and unrecognized files.
    $claims = "$data/tmp/run-claims"
    [void](Request-RunName '2025-12-27_13-00-09')
    Set-Content -LiteralPath "$claims/notes.txt" -Value 'not a claim'
    foreach ($name in '2025-12-27_13-00-00', 'notes.txt') {
        (Get-Item -LiteralPath "$claims/$name").LastWriteTimeUtc = [DateTime]::UtcNow.AddDays(-2)
    }
    $trimmed = Invoke-RunRetention -DataRoot $data -Subjects $newSubject -CurrentRun $fixtureRuns[6]
    if ($trimmed.ClaimsRemoved -ne 1 -or (Test-Path -LiteralPath "$claims/2025-12-27_13-00-00") -or
        !(Test-Path -LiteralPath "$claims/2025-12-27_13-00-09") -or !(Test-Path -LiteralPath "$claims/notes.txt")) {
        throw "Unexpected claim trimming: $($trimmed | ConvertTo-Json -Compress)"
    }

    # Two processes ask for names in the same millisecond. No run folder exists, so only
    # the claim can keep them apart.
    $go = "$data/go"
    $script = "$data/launch.ps1"
    Set-Content -LiteralPath $script -Value @'
param($Tools, $data, $Go, $Ready)
$ErrorActionPreference = 'Stop'
. "$Tools/runs.ps1"
Set-Content -LiteralPath $Ready -Value ready
while (!(Test-Path -LiteralPath $Go)) { Start-Sleep -Milliseconds 1 }
$time = [DateTime]::new(2025, 12, 27, 14, 0, 0, [DateTimeKind]::Utc)
foreach ($index in 1..100) { New-RunId $time @('workspace/test') }
'@
    $launches = foreach ($name in 'first', 'second') {
        $arguments = '-NoProfile', '-File', "`"$script`"", "`"$tools`"", "`"$data`"", "`"$go`"", "`"$data/$name.ready`""
        $process = Start-Process pwsh -ArgumentList $arguments -PassThru -NoNewWindow -RedirectStandardOutput "$data/$name.txt"
        [pscustomobject]@{ Name = $name; Process = $process }
    }
    $deadline = [DateTime]::UtcNow.AddSeconds(60)
    while (@(Get-ChildItem -LiteralPath $data -Filter '*.ready').Count -lt 2) {
        if ([DateTime]::UtcNow -gt $deadline) { throw 'Concurrent launches did not start.' }
        Start-Sleep -Milliseconds 20
    }
    Set-Content -LiteralPath $go -Value go
    foreach ($launch in $launches) {
        if (!$launch.Process.WaitForExit(60000) -or $launch.Process.ExitCode) { throw "Launch $($launch.Name) failed." }
    }
    $claimed = @(foreach ($launch in $launches) { Get-Content -LiteralPath "$data/$($launch.Name).txt" })
    if ($claimed.Count -ne 200 -or @($claimed | Sort-Object -Unique).Count -ne 200) {
        throw "Concurrent launches shared a run name: $($claimed.Count) claimed, $(@($claimed | Sort-Object -Unique).Count) unique"
    }
    Write-Output 'PASS run IDs, Keep 2, default Keep 5, new and unlisted subjects, lists apart from runs, stale and concurrent claims, and preservation of incomplete, malformed and unrelated runs.'
} finally {
    $fixture = Get-Item -LiteralPath $data
    if ($fixture.Parent.FullName -ne $fixtureParent -or
        $fixture.Name -cnotmatch '^run-history-[0-9a-f]{32}$' -or
        ($fixture.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Refusing to remove unverified fixture: $data"
    }
    Remove-Item -LiteralPath $fixture.FullName -Recurse
}
