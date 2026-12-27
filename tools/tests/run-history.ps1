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

function New-HistoryFixture([string] $Subject, [string] $Run, [string] $Result, [string] $FinishedAt) {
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
        $result = @('pass', 'fail', 'blocked')[$index % 3]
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
    Write-Output 'PASS run IDs, Keep 2, default Keep 5, and preservation of incomplete, malformed and unrelated runs.'
} finally {
    $fixture = Get-Item -LiteralPath $data
    if ($fixture.Parent.FullName -ne $fixtureParent -or
        $fixture.Name -cnotmatch '^run-history-[0-9a-f]{32}$' -or
        ($fixture.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Refusing to remove unverified fixture: $data"
    }
    Remove-Item -LiteralPath $fixture.FullName -Recurse
}
