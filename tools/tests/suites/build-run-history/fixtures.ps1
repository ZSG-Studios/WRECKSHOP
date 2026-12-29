# Every case gets a new data root. Run helpers read $data from their caller.
$trees = 'logs', 'testing', 'validation'
$testSubject = 'workspace/test'
$defaultSubject = 'addons/rust/movement'
$unrelatedSubject = 'workspace/build'
$newSubject = 'workspace/discovery'
$unlistedSubject = 'addons/rust/probe'
$baseTime = [DateTime]::new(2025, 12, 27, 12, 0, 0, [DateTimeKind]::Utc)

function Invoke-HistoryFixture([string] $CasePath) {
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
    if ($progress) { $progress.Scratch = 'tmp/' + [IO.Path]::GetFileName($data) }
    try {
        & $CasePath
    } catch {
        Write-Warning "Preserving failed run history fixture and any active child outputs at $data"
        throw
    }
    $fixture = Get-Item -LiteralPath $data
    if ($fixture.Parent.FullName -ne $fixtureParent -or
        $fixture.Name -cnotmatch '^run-history-[0-9a-f]{32}$' -or
        ($fixture.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Refusing to remove unverified fixture: $data"
    }
    Remove-Item -LiteralPath $fixture.FullName -Recurse
}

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

function New-HistoryNames {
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
    $fixtureRuns
}

function New-HistoryCompletions([string[]] $Subjects, [string[]] $Runs) {
    # Create receipts out of order so pruning has to use the run timestamp.
    foreach ($index in 6, 0, 5, 1, 4, 2, 3) {
        $finished = $baseTime.AddMinutes($index).AddSeconds(15).ToString('o')
        $result = @('pass', 'fail', 'blocked', 'listed')[$index % 4]
        foreach ($subject in $Subjects) {
            New-HistoryFixture $subject $Runs[$index] $result $finished
        }
    }
}
